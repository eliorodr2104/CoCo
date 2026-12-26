import AppKit
import Darwin
import SwiftTerm
import Testing
@testable import CoCo

/// Real shells for the tests, with an empty home of their own: none of the person's settings or history is touched.
@MainActor
final class TerminalBench {

    let home: URL

    init() throws {
        home = FileManager.default.temporaryDirectory.appending(path: "CoCoTerminal-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        // Without it zsh asks how to be set up.
        try Data().write(to: home.appending(path: ".zshrc"))
    }

    isolated deinit {
        try? FileManager.default.removeItem(at: home)
    }

    func session(
        shell     : String = "/bin/sh",
        command   : String? = nil,
        grace     : Duration = .milliseconds(300),
        scrollback: Int = TerminalLaunchOptions.defaultScrollbackLines,
        folder    : URL? = nil,
        process   : ShellProcess = ShellProcess()
    ) -> SwiftTermSession {
        SwiftTermSession(
            scope   : TerminalScope(threadID: UUID(), workspaceURL: home),
            options : TerminalLaunchOptions(
                cwd                 : folder ?? home,
                initialCommand      : command,
                environmentOverrides: ["HOME": home.path(percentEncoded: false)],
                scrollbackLines     : scrollback,
                shellOverride       : URL(filePath: shell)
            ),
            title   : nil,
            resolver: LoginShellResolver(),
            grace   : grace,
            process : process
        )
    }

    /// Starts it, and waits for its shell.
    @discardableResult
    static func start(_ session: SwiftTermSession) async throws -> Int32 {
        session.startIfNeeded()
        try await wait { session.isInteractive || session.hasExited }
        guard case .running(let pid?) = session.state else {
            Issue.record("\(session.state)")
            throw CancellationError()
        }
        return pid
    }

    /// Everything in the terminal, scrollback included.
    static func text(of session: SwiftTermSession) throws -> String {
        let isAttached = session.isAttached
        let view       = try #require(session.attachHostView() as? LocalProcessTerminalView)
        if !isAttached { session.detachHostView() }
        return String(decoding: view.getTerminal().getBufferAsData(), as: UTF8.self)
    }

    /// The numbers written after `label`, which the command that writes them does not show itself.
    static func numbers(
        after label: String,
        in session : SwiftTermSession
    ) throws -> [Int32] {
        try text(of: session).matches(of: try Regex("\(label)([0-9]+)", as: (Substring, Substring).self)).compactMap { Int32($0.output.1) }
    }

    static func wait(
        _ timeout     : Duration = .seconds(10),
        sourceLocation: SourceLocation = #_sourceLocation,
        until isDone  : () throws -> Bool
    ) async throws {
        let limit = ContinuousClock.now + timeout
        while try !isDone() {
            try #require(ContinuousClock.now < limit, "Took too long", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// A process that ended and was not collected still counts as there.
    static func isThere(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }

    static func footprint() -> Double {
        var info  = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return Double(info.phys_footprint) / 1_048_576
    }
}
