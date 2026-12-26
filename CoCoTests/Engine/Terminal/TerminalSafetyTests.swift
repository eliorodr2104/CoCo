import AppKit
import Darwin
import SwiftTerm
import Synchronization
import Testing
@testable import CoCo

/// What must not happen with real shells: a command that runs in another folder, that answers a question, or that runs
/// after it was stopped.
@MainActor
@Suite("Terminal safety", .serialized, .timeLimit(.minutes(1)))
struct TerminalSafetyTests {

    private let bench: TerminalBench

    init() throws {
        bench = try TerminalBench()
    }

    private func path(_ name: String) -> String {
        bench.home.appending(path: name).path(percentEncoded: false)
    }

    private func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: path(name))
    }

    private func write(_ text: String, to name: String) throws {
        try Data(text.utf8).write(to: bench.home.appending(path: name))
    }

    // MARK: Folder

    @Test("A folder that cannot be gone to fails, and nothing runs anywhere", arguments: [0o000, 0o444, nil] as [mode_t?])
    func unenterable(_ mode: mode_t?) async throws {
        let folder = bench.home.appending(path: "closed", directoryHint: .isDirectory)
        if let mode {
            try #require(mkdir(path("closed"), mode) == 0)
        } else {
            // A file where the folder was.
            try write("", to: "closed")
        }
        defer { chmod(path("closed"), 0o700) }

        let session = bench.session(command: "touch '\(path("ran"))'", folder: folder)
        session.startIfNeeded()
        session.sendCommand("touch '\(path("ran"))'", execute: true)
        try await TerminalBench.wait { session.hasExited }
        guard case .failed(let reason) = session.state else {
            Issue.record("\(session.state)")
            return
        }
        #expect(reason.contains("closed"))
        try await Task.sleep(for: .milliseconds(200))
        #expect(!exists("ran"))
        await session.terminate()
        #expect(!session.isStuck)
    }

    @Test("A folder that can be gone to and not listed is as good as any")
    func unlisted() async throws {
        try #require(mkdir(path("deep"), 0o111) == 0)
        defer { chmod(path("deep"), 0o700) }
        let session = bench.session(command: "echo code=$(cd . && echo 42)", folder: bench.home.appending(path: "deep"))
        try await TerminalBench.start(session)
        try await TerminalBench.wait { try TerminalBench.numbers(after: "code=", in: session) == [42] }
        await session.terminate()
    }

    private nonisolated struct Resolver: LoginShellResolving {

        let onResolve: @Sendable (_ isMain: Bool) -> Void

        func resolve(override: URL?) -> LoginShell {
            onResolve(pthread_main_np() != 0)
            return LoginShell(executableURL: URL(filePath: "/bin/sh"))
        }
    }

    @Test("The folder and the shell are looked for off the main thread")
    func launchesOffMain() async throws {
        let wasOnMain = Mutex<Bool?>(nil)
        let session   = SwiftTermSession(
            scope   : TerminalScope(threadID: UUID()),
            options : TerminalLaunchOptions(cwd: bench.home, environmentOverrides: ["HOME": bench.home.path(percentEncoded: false)]),
            title   : nil,
            resolver: Resolver { isMain in wasOnMain.withLock { $0 = isMain } },
            grace   : .zero
        )
        try await TerminalBench.start(session)
        #expect(wasOnMain.withLock { $0 } == false)
        await session.terminate()
    }

    // MARK: Questions

    /// `claude` leaves `right`; without its first letter it is `laude`, which leaves `wrong`.
    private func files(asking question: String) -> String {
        """
        claude() { : > "$HOME/right"; }
        laude() { : > "$HOME/wrong"; }
        \(question)
        printf %s "$answer" > "$HOME/answer"

        """
    }

    @Test("A question of the start-up files waits for the person, and the command for the shell", arguments: [
        ("/bin/zsh", ".zshrc", "read -k 1 'answer?update? '"),
        ("/bin/zsh", ".zshrc", "read -sk 1 'answer?update? '"),
        ("/bin/zsh", ".zshrc", "read 'answer?update? '"),
        ("/bin/bash", ".bash_profile", "read -n 1 -p 'update? ' answer"),
        ("/bin/bash", ".bash_profile", "read -sn 1 -p 'update? ' answer"),
        ("/bin/sh", ".profile", "read -n 1 -p 'update? ' answer"),
    ])
    func startupQuestion(_ shell: String, _ file: String, _ question: String) async throws {
        try write(files(asking: question), to: file)
        let session = bench.session(shell: shell)
        session.sendCommand("claude", execute: true)
        try await TerminalBench.wait { try TerminalBench.text(of: session).contains("update? ") }
        try await Task.sleep(for: .seconds(1))
        #expect(!exists("answer") && !exists("right") && !exists("wrong"))

        // The person answers, and then the command has its turn.
        let view = try #require(session.attachHostView() as? LocalProcessTerminalView)
        view.send(txt: question.hasPrefix("read '") ? "n\r" : "n")
        try await TerminalBench.wait { exists("right") }
        #expect(try String(contentsOf: bench.home.appending(path: "answer"), encoding: .utf8) == "n")
        #expect(!exists("wrong"))
        await session.terminate()
    }

    @Test("The read of fish takes a command whole, and none of it runs")
    func fishQuestion() async throws {
        let fish = "/opt/homebrew/bin/fish"
        guard FileManager.default.isExecutableFile(atPath: fish) else { return }

        try FileManager.default.createDirectory(at: bench.home.appending(path: ".config/fish"), withIntermediateDirectories: true)
        try write("""
        function laude; touch ~/wrong; end
        read -n 1 -P 'update? ' answer
        touch ~/answered

        """, to: ".config/fish/config.fish")
        let session = bench.session(shell: fish, command: "claude")
        session.startIfNeeded()
        try await TerminalBench.wait { exists("answered") }
        try await Task.sleep(for: .milliseconds(500))
        #expect(!exists("wrong"))
        await session.terminate()
    }

    @Test("A zsh that takes no pastes gets its command all the same")
    func withoutPastes() async throws {
        try write("unset zle_bracketed_paste\n", to: ".zshrc")
        let session = bench.session(shell: "/bin/zsh", command: "echo sum=$((40 + 2))")
        session.startIfNeeded()
        try await TerminalBench.wait { try TerminalBench.numbers(after: "sum=", in: session) == [42] }
        await session.terminate()
    }

    // MARK: Interrupt

    @Test("Control-C forgets the commands that wait: for the shell to be up, or for a question")
    func interruptForgets() async throws {
        let early = bench.session(shell: "/bin/zsh", command: "touch '\(path("first"))'")
        early.sendCommand("touch '\(path("second"))'", execute: true)
        early.sendInterrupt()
        early.sendCommand("touch '\(path("third"))'", execute: true)
        try await TerminalBench.wait { exists("third") }
        #expect(!exists("first") && !exists("second"))
        await early.terminate()

        try write("sleep 0.6\n", to: ".zshrc")
        let late = bench.session(shell: "/bin/zsh", command: "touch '\(path("fourth"))'")
        try await TerminalBench.start(late)
        try await Task.sleep(for: .milliseconds(200))
        late.sendInterrupt()
        try await Task.sleep(for: .seconds(1.2))
        #expect(!exists("fourth"))
        late.sendCommand("touch '\(path("fifth"))'", execute: true)
        try await TerminalBench.wait { exists("fifth") }
        #expect(!exists("fourth"))
        await late.terminate()
    }

    // MARK: End

    @Test("Ended while it starts, it leaves no shell")
    func endsWhileStarting() async throws {
        for delay in 0 ..< 8 {
            let session = bench.session(command: "touch '\(path("ran"))'")
            session.startIfNeeded()
            try await Task.sleep(for: .microseconds(delay * 400))
            await session.terminate()
            #expect(!session.isInteractive && !session.isStuck)
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(!exists("ran"))
        var pids  = [pid_t](repeating: 0, count: 1024)
        let count = proc_listchildpids(getpid(), &pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        #expect(!pids.prefix(max(0, Int(count))).contains { $0 > 0 && getsid($0) == $0 })
    }

    @Test("A shell that would not end is not said to have been killed")
    func stuck() async throws {
        // Nothing is found to signal, and the shell does not mind its terminal closing.
        let session = bench.session(command: "trap '' HUP; echo set=$((1 + 1)); sleep 30", process: ShellProcess { _ in [:] })
        let shell   = try await TerminalBench.start(session)
        try await TerminalBench.wait { try TerminalBench.numbers(after: "set=", in: session) == [2] }
        await session.terminate()
        #expect(session.isStuck)
        #expect(session.exitCode == nil)
        guard case .failed = session.state else {
            Issue.record("\(session.state)")
            return
        }
        for group in try #require(ShellProcess.groups(in: shell)).keys { killpg(group, SIGKILL) }
    }

    @Test("More output than can be shown at once arrives whole and in order")
    func flood() async throws {
        let session = bench.session(command: "/usr/bin/jot -w 'n=%d' 200000; echo over=$((1 + 1))", scrollback: 1000)
        try await TerminalBench.start(session)
        try await TerminalBench.wait(.seconds(30)) { try TerminalBench.numbers(after: "over=", in: session) == [2] }
        let numbers = try TerminalBench.numbers(after: "n=", in: session)
        #expect(numbers.last == 200_000)
        #expect(numbers == Array((200_001 - Int32(numbers.count)) ... 200_000))
        await session.terminate()
    }
}
