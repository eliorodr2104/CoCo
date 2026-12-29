import AppKit
import Darwin
import SwiftTerm
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Terminal with a real shell", .serialized, .timeLimit(.minutes(1)))
struct SwiftTermSessionTests {

    private let bench: TerminalBench

    init() throws {
        bench = try TerminalBench()
    }

    // MARK: Start

    @Test("Nothing is made until it is asked for")
    func lazy() async throws {
        let registry = TerminalRegistry(engine: SwiftTermEngine())
        let shells   = Self.shells()
        let session  = try #require(await registry.createSession(
            scope  : TerminalScope(threadID: UUID()),
            options: TerminalLaunchOptions(cwd: bench.home, initialCommand: "echo never")
        ) as? SwiftTermSession)
        try await Task.sleep(for: .milliseconds(100))

        #expect(session.state == .idle)
        #expect(Self.shells() == shells)
        let view = Mirror(reflecting: session).children.first { $0.label?.hasSuffix("view") == true }
        #expect(try String(describing: #require(view).value) == "nil")

        await registry.shutdownAll()
        session.startIfNeeded()
        #expect(session.state == .idle)
        #expect(Self.shells() == shells)
    }

    @Test("A folder that is gone starts nothing: the command would run somewhere else")
    func missingFolder() async throws {
        let session = SwiftTermSession(
            scope: TerminalScope(threadID: UUID()), options: TerminalLaunchOptions(cwd: bench.home.appending(path: "gone")),
            title: nil, resolver: LoginShellResolver(), grace: .zero
        )
        session.startIfNeeded()
        try await TerminalBench.wait { session.hasExited }
        guard case .failed = session.state else {
            Issue.record("\(session.state)")
            return
        }
        #expect(session.hasExited)
        await session.terminate()
    }

    @Test("Each shell runs its first command as a login shell, in the folder, and stays for more", arguments: [
        "/bin/sh", "/bin/bash", "/bin/zsh", "/bin/dash", "/opt/homebrew/bin/fish", "/usr/local/bin/fish",
    ])
    func shells(_ shell: String) async throws {
        guard FileManager.default.isExecutableFile(atPath: shell) else { return }

        let isFish  = shell.hasSuffix("fish")
        let session = bench.session(shell: shell, command: isFish
            ? "status is-login; and echo login=(math 40 + 2); echo \"at $PWD\"; echo \"path $PATH\"; echo \"$TERM $COLORTERM\""
            : "case $0 in -*) echo login=$((40 + 2));; esac; echo \"at $PWD\"; echo \"path $PATH\"; echo \"$TERM $COLORTERM\"")
        try await TerminalBench.start(session)
        try await TerminalBench.wait { try TerminalBench.text(of: session).contains("xterm-256color truecolor") }

        let text = try TerminalBench.text(of: session).replacing("\n", with: "")
        #expect(text.contains("login=42"))
        #expect(text.contains("at \(bench.home.resolvingSymlinksInPath().path(percentEncoded: false).dropLast())")
            || text.contains("at /private\(bench.home.path(percentEncoded: false).dropLast())")
            || text.contains("at \(bench.home.path(percentEncoded: false).dropLast())"))
        #expect(text.contains("/usr/bin"))

        // Longer than the 1024 bytes a line can have where the shell does not edit it itself, as `dash` does not.
        if !shell.hasSuffix("dash") {
            // Its next line, and not the one it runs.
            try await Task.sleep(for: .milliseconds(300))
            session.sendCommand("echo \(String(repeating: "x", count: 1500)) | wc -c | tr -d ' ' | sed s/^/count=/", execute: true)
            try await TerminalBench.wait { try TerminalBench.numbers(after: "count=", in: session) == [1501] }
        }
        // One that waits to be run.
        session.sendCommand("echo sum=$((1 + 1))", execute: false)
        try await Task.sleep(for: .milliseconds(200))
        #expect(try TerminalBench.numbers(after: "sum=", in: session).isEmpty)
        session.sendInterrupt()
        #expect(session.isInteractive)

        session.sendCommand("exit 7", execute: true)
        try await TerminalBench.wait { session.hasExited }
        #expect(session.exitCode == 7)
        #expect(session.exitedAt != nil)
        await session.terminate()
    }

    @Test("Control-C stops what runs, and not the shell")
    func interrupt() async throws {
        let session = bench.session(command: "echo pid=$$; sleep 30; echo status=$?")
        session.startIfNeeded()
        try await TerminalBench.wait { try !TerminalBench.numbers(after: "pid=", in: session).isEmpty }
        try await Task.sleep(for: .milliseconds(100))
        session.sendInterrupt()
        session.sendCommand("echo still=$((1 + 1))", execute: true)
        try await TerminalBench.wait(.seconds(5)) { try TerminalBench.numbers(after: "still=", in: session) == [2] }
        #expect(session.isInteractive)
        await session.terminate()
    }

    @Test("The shell gets none of the app's open files")
    func descriptors() async throws {
        // Far from the few numbers a shell uses itself.
        let pipe    = Pipe()
        let leak    = fcntl(pipe.fileHandleForWriting.fileDescriptor, F_DUPFD, 120)
        defer { close(leak) }
        try #require(leak >= 120)
        let session = bench.session(command: "for f in /dev/fd/*; do echo \"open=${f##*/}\"; done; echo over=$((1 + 1))")
        session.startIfNeeded()
        try await TerminalBench.wait { try TerminalBench.numbers(after: "over=", in: session) == [2] }
        let open = try TerminalBench.numbers(after: "open=", in: session)
        #expect(open.contains(0) && !open.contains(leak))
        await session.terminate()
    }

    // MARK: End

    @Test("Ending it leaves neither the shell nor what it started, however stubborn", arguments: [
        "sleep 30 & echo child=$!",
        "nohup sleep 30 >/dev/null 2>&1 & echo child=$!",
        "(trap '' TERM HUP INT; while :; do sleep 1; done) & echo child=$!",
    ])
    func terminate(_ command: String) async throws {
        let session = bench.session(command: command)
        session.startIfNeeded()
        try await TerminalBench.wait { try !TerminalBench.numbers(after: "child=", in: session).isEmpty }
        let child = try #require(try TerminalBench.numbers(after: "child=", in: session).first)
        guard case .running(let running) = session.state, let shell = running else {
            Issue.record("\(session.state)")
            return
        }
        #expect(Self.shells().contains(shell))
        #expect(TerminalBench.isThere(shell) && TerminalBench.isThere(child))
        #expect(getpgid(child) != getpgid(shell), "A job has a group of its own, which the shell's does not reach")

        async let first : Void = session.terminate()
        async let second: Void = session.terminate()
        _ = await (first, second)

        #expect(!TerminalBench.isThere(shell))
        #expect(!TerminalBench.isThere(child))
        #expect(ShellProcess.groups(in: shell)?.isEmpty == true)
        #expect(session.hasExited && !session.isInteractive)
        await session.terminate()
    }

    @Test("A shell left on its own takes its background jobs with it")
    func leftovers() async throws {
        let session = bench.session(command: "nohup sleep 30 >/dev/null 2>&1 & echo child=$! ; exit 3")
        session.startIfNeeded()
        try await TerminalBench.wait { session.hasExited }
        #expect(session.exitCode == 3)
        // Its last words can come after the news of its end.
        try await TerminalBench.wait { try !TerminalBench.numbers(after: "child=", in: session).isEmpty }
        let child = try #require(try TerminalBench.numbers(after: "child=", in: session).first)
        try await TerminalBench.wait { !TerminalBench.isThere(child) }
        await session.terminate()
    }

    @Test("A session goes with its view once it ended, and one that is let go takes its shell along")
    func release() async throws {
        weak var ended: SwiftTermSession?
        weak var view : NSView?
        do {
            let session = bench.session()
            try await TerminalBench.start(session)
            (ended, view) = (session, session.attachHostView())
            await session.terminate()
        }
        // The view keeps itself for the length of a frame it asked for.
        try await TerminalBench.wait(.seconds(2)) { ended == nil && view == nil }

        weak var dropped: SwiftTermSession?
        var shell: Int32 = 0
        do {
            let session = bench.session()
            try await TerminalBench.start(session)
            if case .running(let pid?) = session.state { shell = pid }
            dropped = session
        }
        #expect(shell > 0)
        try await TerminalBench.wait(.seconds(2)) { dropped == nil && !TerminalBench.isThere(shell) }
    }

    // MARK: View

    @Test("Moving the view between hosts, and to none, does not touch the shell")
    func reparenting() async throws {
        let session = bench.session(command: "echo first=$((1 + 1)); sleep 0.6; echo second=$((2 + 2))")
        let window  = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 900, height: 500), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let card    = TerminalHostContainerView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let details = TerminalHostContainerView(frame: NSRect(x: 400, y: 0, width: 500, height: 500))
        window.contentView?.addSubview(card)
        window.contentView?.addSubview(details)

        card.host(session)
        try await TerminalBench.start(session)
        let state = session.state
        let view  = try #require(card.subviews.first)
        #expect(view.window === window && view.frame == card.bounds)
        try await TerminalBench.wait { try TerminalBench.numbers(after: "first=", in: session) == [2] }

        // To none while it still works.
        card.host(nil)
        #expect(view.window == nil && view.superview == nil && !session.isAttached)
        try await TerminalBench.wait { try TerminalBench.numbers(after: "second=", in: session) == [4] }

        // To the other one, and from it back without letting go first. Updated or dismantled late, the one it was taken
        // from leaves it alone.
        details.host(session)
        #expect(view.superview === details && view.frame == details.bounds)
        card.host(session)
        #expect(view.superview === card)
        details.host(session)
        #expect(view.superview === card)
        details.host(nil)
        #expect(view.superview === card && session.isAttached)

        #expect(session.state == state)
        #expect(try TerminalBench.numbers(after: "first=", in: session) == [2])
        session.sendCommand("echo third=$((3 + 3))", execute: true)
        try await TerminalBench.wait { try TerminalBench.numbers(after: "third=", in: session) == [6] }
        await session.terminate()
        window.close()
    }

    @Test("The theme reaches the view, made before or after it")
    func theme() async throws {
        let session = bench.session()
        session.applyTheme(.nord, appearance: .dark)
        let view = try #require(session.attachHostView() as? LocalProcessTerminalView)
        #expect(Self.hex(view.nativeBackgroundColor) == 0x181C26)
        session.applyTheme(.solarized, appearance: .light)
        #expect(Self.hex(view.nativeBackgroundColor) == 0xFDF6E3)
        #expect(Self.hex(view.selectedTextForegroundColor) == 0x073642)
        await session.terminate()
    }

    @Test("A program can neither read the pasteboard nor write to it")
    func pasteboard() async throws {
        let session = bench.session(command: "printf '\\033]52;c;%s\\007' Q29Db1Rlcm1pbmFsV3JpdGU=; echo wrote=$((1 + 1))")
        let view    = try #require(session.attachHostView() as? LocalProcessTerminalView)
        #expect(view.terminalDelegate is SwiftTermBridge)
        #expect(view.terminalDelegate?.clipboardRead(source: view) == nil)

        try await TerminalBench.start(session)
        try await TerminalBench.wait { try TerminalBench.numbers(after: "wrote=", in: session) == [2] }
        #expect(NSPasteboard.general.string(forType: .string) != "CoCoTerminalWrite")
        await session.terminate()
    }

    @Test("The view draws with the font that has the icons")
    func font() async throws {
        let session = bench.session()
        let view    = try #require(session.attachHostView() as? LocalProcessTerminalView)
        #expect(view.font == TerminalFontResolver.installed)
        await session.terminate()
    }

    @Test("Scrollback keeps the last 20,000 lines")
    func scrollback() async throws {
        let session = bench.session(command: "stty -echo; echo ready=$((1 + 1))")
        session.startIfNeeded()
        try await TerminalBench.wait { try TerminalBench.numbers(after: "ready=", in: session) == [2] }
        let before = TerminalBench.footprint()
        session.sendCommand(
            "i=1; while [ $i -le 25000 ]; do echo \"line=$i the quick brown fox jumps over the lazy dog, again\"; i=$((i+1)); done; echo over=$((1 + 1))",
            execute: true
        )
        try await TerminalBench.wait(.seconds(40)) { try Self.scrollbackRows(of: session) == 20_000 }
        try await TerminalBench.wait { try TerminalBench.numbers(after: "over=", in: session) == [2] }
        let used  = TerminalBench.footprint() - before
        let lines = try TerminalBench.numbers(after: "line=", in: session)
        #expect(lines.last == 25_000)
        #expect((20_000 ... 20_024).contains(lines.count))
        #expect(lines == Array((25_000 - Int32(lines.count) + 1) ... 25_000))
        #expect(used < 200)
        print("TERMINAL scrollback footprint MB", used)
        await session.terminate()
        try await Task.sleep(for: .milliseconds(200))
        print("TERMINAL after terminate MB", TerminalBench.footprint() - before)
    }

    private static func scrollbackRows(of session: SwiftTermSession) throws -> Int {
        try #require(session.attachHostView() as? LocalProcessTerminalView).getTerminal().getTopVisibleRow()
    }

    private static func hex(_ color: NSColor) -> Int {
        [color.redComponent, color.greenComponent, color.blueComponent].reduce(0) { $0 << 8 | Int(($1 * 255).rounded()) }
    }

    /// The app's children that lead a session, as a terminal's shell does and no other tool of the app.
    private static func shells() -> Set<Int32> {
        var pids  = [pid_t](repeating: 0, count: 1024)
        let count = proc_listchildpids(getpid(), &pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return Set(pids.prefix(max(0, Int(count))).filter { $0 > 0 && getsid($0) == $0 })
    }
}
