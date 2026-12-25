#if os(macOS)
import AppKit
import Testing
@testable import CoCo

struct PermissionModeTests {

    @Test("The agents' own modes have an icon, one or two words and a line, and none that never asks is offered")
    func presentsKnownModes() {
        let modes = PermissionModes.claude.offered + PermissionModes.codex.offered
        #expect(modes.map(\.id) == ["default", "acceptEdits", "plan", "on-request", "untrusted"])
        #expect(modes.map(\.compactTitle) == ["Ask", "Edits", "Plan", "Ask", "Strict"])
        #expect(modes.map(\.symbolName) == ["hand.raised", "pencil.line", "list.bullet.indent", "hand.raised", "shield.lefthalf.filled"])
        #expect(modes.allSatisfy { $0.summary == $0.detail })
    }

    @Test("Another agent's modes are guessed from their names, and one that asks for nothing never gets the hand", arguments: [
        ("auto_edit", "Auto Edit", "pencil.line"), ("code", "Code", "pencil.line"), ("ask", "Ask", "hand.raised"),
        ("read-only", "Read Only", "eye"), ("architect", "Architect", "list.bullet.indent"), ("x", "Turbo", "slider.horizontal.3"),
        ("dontAsk", "Don’t Ask", "exclamationmark.shield"), ("bypassPermissions", "Default", "exclamationmark.shield"),
        ("yolo", "YOLO", "exclamationmark.shield"), ("full-access", "Full Access", "exclamationmark.shield"), ("m", "Don't ask", "exclamationmark.shield"),
        ("task", "Task", "slider.horizontal.3"), ("", "Agent’s default", "hand.raised"),
    ])
    func guessesIcons(id: String, title: String, symbol: String) {
        #expect(PermissionMode(id: id, title: title).symbolName == symbol)
        #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil)
    }

    @Test("A long name and a long description are cut to what fits")
    func isShort() {
        let mode = PermissionMode(id: "x", title: "Ask before each command", detail: "Reads any file of the project without a question first. Then more.\nAnd more.")
        #expect(mode.compactTitle == "Ask before")
        #expect(mode.summary == "Reads any file of the project without a…")
        #expect(PermissionMode(id: "x", title: "X", detail: "First. Second.").summary == "First")
        #expect(PermissionMode(id: "x", title: "X").summary == nil)
        #expect(PermissionModes.codex.mode("gone") == PermissionMode(id: "gone", title: "gone"))
    }
}
#endif
