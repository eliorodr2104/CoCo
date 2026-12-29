import Darwin
import Foundation
import Synchronization
import Testing
@testable import CoCo

@Suite("Processes of a terminal", .serialized, .timeLimit(.minutes(1)))
struct ShellProcessTests {

    /// Starts `script` as the leader of a session, as a terminal's shell is.
    private func start(
        _ script  : String,
        in process: ShellProcess
    ) throws -> pid_t {
        let pid = try process.start(onExit: {}) { () throws(ShellLaunchFailure) in try spawn(script, flags: POSIX_SPAWN_SETSID) }
        return try #require(pid)
    }

    private func spawn(_ script: String, flags: Int32) throws(ShellLaunchFailure) -> pid_t {
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(flags | POSIX_SPAWN_CLOEXEC_DEFAULT))
        var arguments: [UnsafeMutablePointer<CChar>?] = ["sh", "-c", script].map { strdup($0) } + [nil]
        defer { arguments.forEach { free($0) } }
        var pid : pid_t = 0
        let code = posix_spawn(&pid, "/bin/sh", nil, &attributes, &arguments, nil)
        if code != 0 { throw .shell("sh", errno: code) }
        return pid
    }

    @Test("The shell's number stays taken for as long as anything is left in its session")
    func held() async throws {
        let process = ShellProcess()
        let shell   = try start("sleep 30 & exit 3", in: process)
        #expect(await process.finalStatus() == 3 << 8)
        // Over, and still there to be collected: no other process can get its number.
        #expect(kill(shell, 0) == 0)
        #expect(ShellProcess.groups(in: shell)?.count == 1)

        #expect(await process.end(grace: .zero))
        #expect(kill(shell, 0) == -1 && errno == ESRCH)
        #expect(process.status == 3 << 8)
    }

    @Test("Not being able to look is not the same as finding nothing")
    func blind() async throws {
        let isBlind = Mutex(true)
        let process = ShellProcess { session in
            isBlind.withLock { $0 } ? nil : ShellProcess.groups(in: session)
        }
        let shell = try start("sleep 30 & exit 0", in: process)
        #expect(await process.finalStatus() == 0)
        #expect(await !process.end(grace: .zero, patience: .milliseconds(50)))
        #expect(ShellProcess.groups(in: shell)?.isEmpty == false)

        // Asked again once it can see.
        isBlind.withLock { $0 = false }
        #expect(await process.end(grace: .zero))
        #expect(ShellProcess.groups(in: shell)?.isEmpty == true)
    }

    @Test("A caller that is cancelled still finds everything gone")
    func cancelled() async throws {
        let bench   = try TerminalBench()
        let marker  = bench.home.appending(path: "deaf").path(percentEncoded: false)
        let process = ShellProcess()
        let shell   = try start("trap '' TERM HUP; : > '\(marker)'; sleep 30", in: process)
        // Before that the first signal ends it, and nothing has to be killed.
        try await TerminalBench.wait { FileManager.default.fileExists(atPath: marker) }
        let task    = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await process.end(grace: .milliseconds(50))
        }
        #expect(await task.value)
        #expect(kill(shell, 0) == -1)
        #expect(process.status == SIGKILL)
    }

    @Test("What is not in the shell's session is not signalled, even if it is said to be")
    func foreign() async throws {
        let other = try spawn("sleep 30", flags: POSIX_SPAWN_SETSID)
        defer {
            killpg(other, SIGKILL)
            waitpid(other, nil, 0)
        }
        let process = ShellProcess { _ in [other: other] }
        let shell   = try start("sleep 30", in: process)
        #expect(await !process.end(grace: .milliseconds(20), patience: .milliseconds(20)))
        #expect(waitpid(other, nil, WNOHANG) == 0)

        killpg(shell, SIGKILL)
        // It would not be found gone either, with that one always there.
        #expect(await process.finalStatus() == SIGKILL)
        waitpid(shell, nil, 0)
        #expect(await process.end(grace: .zero))
        #expect(waitpid(other, nil, WNOHANG) == 0)
    }

    @Test("Told to end first, it starts nothing, and told while it starts, it leaves nothing")
    func closed() async throws {
        let early = ShellProcess()
        #expect(await early.end(grace: .zero))
        let none = try early.start(onExit: {}) { () throws(ShellLaunchFailure) in
            Issue.record("Started")
            return 0
        }
        #expect(none == nil)

        let late   = ShellProcess()
        let shell  = Mutex<pid_t>(0)
        let ending = Mutex<Task<Bool, Never>?>(nil)
        let given  = try late.start(onExit: {}) { () throws(ShellLaunchFailure) in
            ending.withLock { $0 = Task.detached { await late.end(grace: .zero) } }
            usleep(100_000)
            let pid = try spawn("sleep 30", flags: POSIX_SPAWN_SETSID)
            shell.withLock { $0 = pid }
            return pid
        }
        #expect(given == nil)
        #expect(await ending.withLock { $0 }?.value == true)
        #expect(kill(shell.withLock { $0 }, 0) == -1)
    }
}
