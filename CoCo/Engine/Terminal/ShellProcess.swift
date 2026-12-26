#if os(macOS)
import Darwin
import Foundation
import Synchronization

/// The process side of one terminal: collects the shell's exit, and ends it with everything it started.
///
/// SwiftTerm starts the shell with `forkpty`, which makes it the leader of its own session. An interactive shell gives
/// each job its own process group and ignores `SIGTERM`, so signalling the shell's group ends neither. What counts here
/// is the session: every group in it is signalled. What makes a session of its own (`setsid`) left the terminal on
/// purpose and is not followed.
///
/// The lock only covers the few fields the main actor, `end(grace:)` and a `deinit` share, and never a wait.
nonisolated final class ShellProcess: Sendable {

    private struct State {

        /// The shell's process, which is also its session.
        var pid     : pid_t = 0
        var status  : Int32?
        /// Its number may be another process's from here on.
        var isReaped = false
        /// Nothing of the session is left, so nothing may be signalled any more.
        var isGone   = false
    }

    private static let interval    : Duration = .milliseconds(10)
    /// How long what was killed has to disappear.
    private static let killPatience: Duration = .seconds(1)

    private let state = Mutex(State())

    /// What `waitpid` said of the shell, once it ended.
    var status: Int32? { state.withLock(\.status) }

    func adopt(_ pid: pid_t) {
        state.withLock { $0.pid = pid }
    }

    /// Collects the exit of the shell if it ended. SwiftTerm does so too, asks only once and can be too early, or be
    /// second to this: `reported` is what it got, which counts when it was first.
    @discardableResult
    func collect(reported: Int32? = nil) -> Int32? {
        state.withLock { state in
            if state.pid > 0, !state.isReaped {
                var status: Int32 = 0
                let answer = waitpid(state.pid, &status, WNOHANG)
                if answer == state.pid {
                    state.status   = status
                    state.isReaped = true
                } else if answer == -1, errno == ECHILD {
                    state.isReaped = true
                }
            }
            if state.isReaped, state.status == nil {
                state.status = reported
            }
            return state.status
        }
    }

    /// Asks everything in the terminal to end, insists after `grace`, and returns when it is gone.
    ///
    /// `SIGHUP` is what a closing terminal sends, and the one interactive shells obey; `SIGCONT` lets a stopped job hear
    /// it. A process of another user, as under `sudo`, cannot be signalled: it is waited for no longer than the rest.
    @concurrent
    func end(grace: Duration) async {
        let clock    = ContinuousClock()
        let patience = clock.now + grace
        let limit    = patience + Self.killPatience
        var asked    : Set<pid_t> = []

        while !isGone, clock.now < limit {
            let groups = groups()
            if clock.now < patience {
                for group in groups.subtracting(asked) {
                    for signal in [SIGTERM, SIGHUP, SIGCONT] {
                        killpg(group, signal)
                    }
                }
                asked.formUnion(groups)
            } else {
                for group in groups {
                    killpg(group, SIGKILL)
                }
            }
            // Not cut short by a cancelled caller: the processes are there all the same.
            try? await Task.sleep(for: Self.interval)
        }
    }

    /// For a session that goes without `end(grace:)`: kills everything at once, and collects it afterwards.
    func abandon() {
        guard !isGone else { return }

        for group in groups() {
            killpg(group, SIGKILL)
        }
        Task.detached { await self.end(grace: .zero) }
    }

    /// Whether there is nothing left to end. True for good once it was, as the numbers can be given out again.
    private var isGone: Bool {
        collect()
        let (pid, isReaped, isGone) = state.withLock { ($0.pid, $0.isReaped, $0.isGone) }
        if isGone || pid <= 0 { return true }
        guard isReaped, groups().isEmpty else { return false }

        state.withLock { $0.isGone = true }
        return true
    }

    /// The process groups in the shell's session: never this app's own, nor any before the shell has its session.
    private func groups() -> Set<pid_t> {
        let session = state.withLock { $0.isGone ? 0 : $0.pid }
        return Self.groups(in: session)
    }

    static func groups(in session: pid_t) -> Set<pid_t> {
        guard session > 1, session != getsid(0) else { return [] }

        // Some may start between the two calls.
        var pids  = [pid_t](repeating: 0, count: max(0, Int(proc_listallpids(nil, 0))) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        let own   = getpgrp()
        return Set(
            pids.prefix(max(0, Int(count)))
                .filter { $0 > 1 && getsid($0) == session }
                .map { getpgid($0) }
                .filter { $0 > 1 && $0 != own }
        )
    }

    /// Keeps the app's open files out of the next shell. `forkpty` hands down all that are not marked, unlike `Process`:
    /// a shell holding the other end of an agent's input would keep that agent from ever seeing it closed.
    static func keepDescriptorsFromChildren() {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let size   = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return }

        var files  = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride + 16)
        let filled = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, &files, Int32(files.count * stride))
        for file in files.prefix(max(0, Int(filled)) / stride) where file.proc_fd > STDERR_FILENO {
            let flags = fcntl(file.proc_fd, F_GETFD)
            if flags >= 0, flags & FD_CLOEXEC == 0 {
                _ = fcntl(file.proc_fd, F_SETFD, flags | FD_CLOEXEC)
            }
        }
    }
}
#endif
