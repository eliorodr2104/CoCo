#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Provider status line")
struct ProviderStatusLineTests {

    @Test("What is on several lines is told on one, with nothing left out", arguments: [
        ("Connected and signed in.", "Connected and signed in."),
        ("npm failed:\n  no such file\r\n\nTry again.\n", "npm failed: no such file Try again."),
        ("", ""),
    ])
    func line(text: String, expected: String) {
        #expect(ProviderStatusLine.line(text) == expected)
    }

    @Test("It is one line tall however much there is to say, and however narrow it is")
    func height() {
        func height(_ text: String) -> CGFloat {
            let line = ProviderStatusLine(text: text, badge: .failed).frame(width: 240)
            return NSHostingView(rootView: line).fittingSize.height
        }
        #expect(height("Short") == height(String(repeating: "It did not answer.\n", count: 30)))
    }

    @Test("What is quiet after the words, and all that was said behind them, take no line of their own")
    func rest() {
        func height(_ line: ProviderStatusLine) -> CGFloat { NSHostingView(rootView: line.frame(width: 240)).fittingSize.height }
        let plain = height(ProviderStatusLine(text: "Connected and signed in", badge: .connected))
        #expect(plain == height(ProviderStatusLine(text: "Connected and signed in", badge: .connected, detail: "Claude Code 2.1.0 · 14:03")))
        #expect(plain == height(ProviderStatusLine(failure: ProviderFailure("fatal: it broke\n" + String(repeating: "and more\n", count: 30)))))
    }
}
#endif
