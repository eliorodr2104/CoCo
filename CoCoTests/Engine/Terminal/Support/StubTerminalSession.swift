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
    private(set) var terminations = 0

    init(scope: TerminalScope) {
        self.scope = scope
    }

    func startIfNeeded() { state = .running(pid: nil) }

    func exit(at date: Date) {
        state    = .exited(code: 0)
        exitedAt = date
    }

    func terminate() async {
        terminations += 1
        try? await Task.sleep(for: .milliseconds(20))
        if !hasExited { exit(at: .now) }
    }

    func sendCommand(_ command: String, execute: Bool) {}
    func sendInterrupt() {}
    func applyTheme(_ theme: CoCoTheme, appearance: ColorScheme) {}
    func attachHostView() -> NSView { NSView() }
    func detachHostView() {}
}
