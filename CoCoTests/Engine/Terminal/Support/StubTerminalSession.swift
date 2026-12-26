import AppKit
import Observation
import SwiftUI
@testable import CoCo

/// A terminal without a shell.
@Observable
final class StubTerminalSession: TerminalSessionProtocol {

    nonisolated let id = UUID()
    nonisolated let scope: TerminalScope

    var title         = "Stub"
    var cwd           = URL(filePath: "/")
    var state         = TerminalSessionState.idle
    var exitedAt      : Date?
    var isAttached    = false
    var isInteractive = false
    var isStuck       = false
    /// Called while it ends.
    var onTerminate   : (() async -> Void)?
    private(set) var terminations = 0
    /// What was sent, with a `⏎` after what was to run.
    private(set) var commands: [String] = []

    init(
        scope: TerminalScope,
        cwd  : URL = URL(filePath: "/"),
        title: String? = nil
    ) {
        self.scope = scope
        self.cwd   = cwd
        self.title = title ?? "Stub"
    }

    func startIfNeeded() {
        if state == .idle { state = .running(pid: nil) }
    }

    func exit(at date: Date) {
        state    = .exited(code: 0)
        exitedAt = date
    }

    func terminate() async {
        terminations += 1
        await onTerminate?()
        try? await Task.sleep(for: .milliseconds(20))
        if !hasExited { exit(at: .now) }
    }

    func sendCommand(_ command: String, execute: Bool) {
        startIfNeeded()
        commands.append(execute ? command + "⏎" : command)
    }

    func sendInterrupt() {}
    func applyTheme(_ theme: CoCoTheme, appearance: ColorScheme) {}
    func attachHostView() -> NSView { NSView() }
    func detachHostView() {}
}
