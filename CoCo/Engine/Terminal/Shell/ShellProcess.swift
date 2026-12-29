#if os(macOS)
import Darwin
import Dispatch
import Foundation
import os
import Synchronization

/// The process side of one terminal: the shell from its start until it is gone with everything it started.
///
/// The shell leads a session of its own. An interactive one gives each job its own process group and ignores `SIGTERM`,
/// so signalling the shell's group ends neither. What counts here is the session: every group in it is signalled. What
/// makes a session of its own (`setsid`) left the terminal on purpose and is not followed.
///
/// The system gives a number out again once its process is collected. So the shell, though ended, is collected last, when
/// nothing is left in its session: until then its number, which is also the session's, cannot be another's, and after that
/// nothing is signalled. Nobody else collects it.
///
/// The lock covers the state and the signals, which must not come after the collection, and never a wait.
nonisolated final class ShellProcess: Sendable {

    private enum Phase: Equatable {

        case unborn
        case starting
        /// Not collected yet, whether it runs or not.
        case held(pid_t)
        case gone
    }

    private struct State {

        var phase    = Phase.unborn
        /// As `waitpid` gives it, once the shell ended.
        var status  : Int32?
        /// Nothing may be started any more.
        var isClosed = false
    }

    /// The groups of a session, each with a process that is in it.
    typealias Groups = [pid_t: pid_t]

    private static let log                     = Logger(subsystem: "app.coco", category: "Terminal")
    private static let interval    : Duration = .milliseconds(10)
    /// How long what was killed has to disappear.
    private static let killPatience: Duration = .seconds(1)

    private let state      = Mutex(State())
    private let findGroups : @Sendable (_ session: pid_t) -> Groups?

    /// `findGroups` gives `nil` when it could not look, which is not the same as finding none.
    init(findGroups: @escaping @Sendable (_ session: pid_t) -> Groups? = ShellProcess.groups) {
        self.findGroups = findGroups
    }

    // MARK: Start

    /// Starts the shell with `spawn`, once, and calls `onExit` when it ends. `nil` when it was told to end before it was
    /// up; one that came up meanwhile is ended.
    func start(
        onExit : @escaping @Sendable () -> Void,
        _ spawn: () throws(ShellLaunchFailure) -> pid_t
    ) throws(ShellLaunchFailure) -> pid_t? {
        let mayStart = state.withLock { state in
            guard state.phase == .unborn, !state.isClosed else { return false }

            state.phase = .starting
            return true
        }
        guard mayStart else { return nil }

        let pid: pid_t
        do {
            pid = try spawn()
        } catch {
            state.withLock { $0.phase = .gone }
            throw error
        }
        // While nobody can collect it yet, after which this would watch another.
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .global(qos: .userInitiated))
        source.setEventHandler {
            source.cancel()
            onExit()
        }
        source.activate()

        let isWanted = state.withLock { state in
            state.phase = .held(pid)
            return !state.isClosed
        }
        guard isWanted else {
            abandon()
            return nil
        }
        return pid
    }

    // MARK: End

    /// What `waitpid` would say of the shell, once it ended. Asking does not collect it.
    var status: Int32? {
        state.withLock { state in
            guard case .held(let pid) = state.phase else { return state.status }

            // Once it is known too, to be sure that the shell is still there to be collected.
            var info = siginfo_t()
            if waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT | WNOHANG) == 0 {
                if state.status == nil, info.si_pid == pid {
                    state.status = switch info.si_code {
                    case CLD_EXITED: (info.si_status & 0xFF) << 8
                    case CLD_DUMPED: info.si_status & 0x7F | 0x80
                    default:         info.si_status & 0x7F
                    }
                }
            } else if errno == ECHILD {
                // Collected behind our back, so the number is no longer ours to use.
                state.phase = .gone
            }
            return state.status
        }
    }

    /// The status of a shell that is ending, which can be told of a moment before it can be asked for.
    @concurrent
    func finalStatus() async -> Int32? {
        while status == nil, state.withLock({ $0.phase != .gone }) {
            try? await Task.sleep(for: Self.interval)
        }
        return status
    }

    /// Asks everything in the terminal to end, insists after `grace`, and returns when it is gone. Says `false` when
    /// something is still there after `patience` more, or may be, and then it can be asked again.
    ///
    /// `SIGHUP` is what a closing terminal sends, and the one interactive shells obey; `SIGCONT` lets a stopped job hear
    /// it. A process of another user, as under `sudo`, cannot be signalled: it is waited for no longer than the rest.
    ///
    /// Not cut short by a cancelled caller: the processes are there all the same.
    @discardableResult
    func end(
        grace   : Duration,
        patience: Duration = killPatience
    ) async -> Bool {
        await Task.detached { await self.endAll(grace: grace, patience: patience) }.value
    }

    private func endAll(
        grace   : Duration,
        patience: Duration
    ) async -> Bool {
        state.withLock { state in
            state.isClosed = true
            if state.phase == .unborn { state.phase = .gone }
        }
        let clock = ContinuousClock()
        let mercy = clock.now + grace
        let limit = mercy + patience
        var asked : Set<pid_t> = []

        while !collectIfAlone() {
            guard clock.now < limit else {
                Self.log.error("A terminal's processes did not end in the time they had")
                return false
            }
            let groups = currentGroups()
            if clock.now < mercy {
                asked.formUnion(signal([SIGTERM, SIGHUP, SIGCONT], to: groups.filter { !asked.contains($0.key) }))
            } else {
                signal([SIGKILL], to: groups)
            }
            try? await Task.sleep(for: Self.interval)
        }
        return true
    }

    /// For a session that goes without `end(grace:)`: kills everything, and collects it afterwards.
    func abandon() {
        Task.detached { await self.end(grace: .zero) }
    }

    /// Whether nothing is left. Collects the shell when it is the last.
    private func collectIfAlone() -> Bool {
        let hasEnded = status != nil
        switch state.withLock(\.phase) {
        case .unborn, .gone:
            return true
        case .starting:
            return false
        case .held(let pid):
            // Twice: what starts another and leaves in the middle of a look can hide it from that one.
            guard hasEnded, findGroups(pid)?.isEmpty == true, findGroups(pid)?.isEmpty == true else { return false }

            state.withLock { state in
                guard state.phase == .held(pid) else { return }

                waitpid(pid, nil, WNOHANG)
                state.phase = .gone
            }
            return true
        }
    }

    /// Those of the session, or just the shell's when there is no way to know the others.
    private func currentGroups() -> Groups {
        guard case .held(let pid) = state.withLock(\.phase) else { return [:] }

        return findGroups(pid) ?? [pid: pid]
    }

    /// Only while the shell is held, and only a group that still has its process in this session. Gives those it did.
    @discardableResult
    private func signal(
        _ signals: [Int32],
        to groups: Groups
    ) -> [pid_t] {
        state.withLock { state in
            guard case .held(let session) = state.phase else { return [] }

            let reached = groups.filter { getsid($0.value) == session && getpgid($0.value) == $0.key }.map(\.key)
            for group in reached {
                for signal in signals {
                    killpg(group, signal)
                }
            }
            return reached
        }
    }

    /// The process groups in a session, never this app's own; `nil` when the system did not say. What ended and was not
    /// collected is in none.
    static func groups(in session: pid_t) -> Groups? {
        guard session > 1, session != getsid(0) else { return [:] }

        var pids  = [pid_t](repeating: 0, count: 1024)
        var count = 0
        repeat {
            // Full, there may be more.
            if count > 0 { pids = [pid_t](repeating: 0, count: pids.count * 2) }
            count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride)))
            guard count > 0 else { return nil }
        } while count >= pids.count

        let own = getpgrp()
        var groups: Groups = [:]
        for pid in pids.prefix(count) where pid > 1 && getsid(pid) == session {
            let group = getpgid(pid)
            if group > 1, group != own {
                groups[group] = pid
            }
        }
        return groups
    }
}
#endif
