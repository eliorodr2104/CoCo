#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Commands under an error")
struct ErrorRecoveryChipsViewTests {

    @Test("Copy only copies, and Run only runs")
    func copyDoesNotRun() async throws {
        var copied: [String] = []
        var ran   : [String] = []
        var ranBeforeCopy = 0
        let host  = NSHostingView(rootView: ErrorRecoveryChipsView(
            suggestions: [TerminalCommandSuggestion(label: "Sign in", command: "codex login")],
            style      : TranscriptStyle(),
            onRun      : { ran.append($0.command) },
            onCopy     : { copied.append($0) }
        ))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 120), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView          = host
        defer { window.close() }
        window.setFrameOrigin(CGPoint(x: -6000, y: -3000))
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()

        func click(at point: CGPoint) throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                )))
            }
        }
        // Along the whole header from its right end, where Run is: every press does one thing or none.
        let y = host.bounds.midY + host.fittingSize.height / 2 - CodeLanguageStyle.headerHeight / 2
        for x in stride(from: host.bounds.maxX - 2, to: 0, by: -8) {
            let before = copied.count + ran.count
            try click(at: CGPoint(x: x, y: y))
            #expect(copied.count + ran.count <= before + 1)
            if copied.isEmpty { ranBeforeCopy = ran.count }
        }
        #expect(ranBeforeCopy > 0 && ran.count == ranBeforeCopy)
        #expect(!copied.isEmpty)
        #expect(Set(ran) == ["codex login"] && Set(copied) == ["codex login"])
    }
}
#endif
