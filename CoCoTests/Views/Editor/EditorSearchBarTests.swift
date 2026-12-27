#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The search over a file's text, in a window that is never shown.
@MainActor
@Suite("Editor search bar", .serialized, .timeLimit(.minutes(1)))
final class EditorSearchBarTests {

    /// SwiftUI gives the keyboard to its fields only in the window in front.
    private final class FrontWindow: NSWindow {

        override var isKeyWindow : Bool { true }
        override var canBecomeKey: Bool { true }
    }

    private let window: NSWindow = {
        let window = FrontWindow(
            contentRect: CGRect(x: 0, y: 0, width: 520, height: 400),
            styleMask  : [.titled],
            backing    : .buffered,
            defer      : false
        )
        window.isReleasedWhenClosed = false
        return window
    }()

    isolated deinit {
        window.contentView = nil
        window.close()
    }

    private func key(_ character: String, code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with                       : .keyDown,
            location                   : .zero,
            modifierFlags              : modifiers,
            timestamp                  : 0,
            windowNumber               : window.windowNumber,
            context                    : nil,
            characters                 : character,
            charactersIgnoringModifiers: character,
            isARepeat                  : false,
            keyCode                    : code
        ))
    }

    /// By way of the app: the editor listens to its keys.
    private func find() throws { NSApplication.shared.sendEvent(try key("f", code: 3, .command)) }

    private func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !isDone() {
            try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// The field that is written in, if one is.
    private var field: NSTextView? {
        (window.firstResponder as? NSTextView).flatMap { $0.isFieldEditor ? $0 : nil }
    }

    @Test("⌘F puts the keyboard in the words, Return goes on from there, and Esc gives it back to the text")
    func takesTheKeyboard() async throws {
        let folder   = try ProjectFolder(["Notes.swift": "one two one two one\n"])
        let document = EditorDocument(url: folder.url("Notes.swift"), folder: folder.root, files: EditorFileStore())
        await document.open()
        document.takeKeyboard()
        let search = document.search
        window.contentView = NSHostingView(rootView: EditorDocumentView(document: document, onOpen: { _ in }))
        try await wait { document.hasKeyboard }

        try find()
        try await wait { field != nil }
        field?.insertText("one", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await wait { search.places.count == 3 && !search.isLooking }
        #expect(search.query.words == "one" && search.current == 0)

        window.sendEvent(try key("\r", code: 36))
        try await wait { search.current == 1 }
        #expect(document.surface?.selection == NSRange(location: 8, length: 3))
        // And it is still written in.
        try await wait { field != nil }

        // As it was left, once the file is on screen again, and without the keyboard.
        window.contentView = NSView()
        window.contentView = NSHostingView(rootView: EditorDocumentView(document: document, onOpen: { _ in }))
        try await wait { (document.surface as? CodeEditorSurface)?.view.window === window }
        try await Task.sleep(for: .milliseconds(200))
        #expect(search.isOpen && field == nil)

        document.takeKeyboard()
        try find()
        try await wait { field != nil }
        window.sendEvent(try key("\u{1b}", code: 53))
        try await wait { !search.isOpen && document.surface?.hasKeyboard == true }
        #expect(document.surface?.selection == NSRange(location: 8, length: 3))
    }
}
#endif
