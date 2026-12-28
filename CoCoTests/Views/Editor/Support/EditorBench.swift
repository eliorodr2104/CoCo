#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI
import Testing
@testable import CoCo

/// The editor itself, in a window that is never shown.
@MainActor
class EditorBench {

    /// The editor listens to keys only in the window in front, and what moves in it rests in one that is covered.
    private final class FrontWindow: NSWindow {

        var isCovered = false

        override var isKeyWindow   : Bool { true }
        override var canBecomeKey  : Bool { true }
        override var occlusionState: NSWindow.OcclusionState { isCovered ? [] : .visible }
    }

    nonisolated static let words = (1...40).map { "word\($0)" }.joined(separator: " ")
    nonisolated static let lines = (1...400).map { "line \($0)\n" }.joined()

    let window: NSWindow = {
        let window = FrontWindow(
            contentRect: CGRect(x: 0, y: 0, width: 420, height: 300),
            styleMask  : [.titled],
            backing    : .buffered,
            defer      : false
        )
        window.isReleasedWhenClosed = false
        return window
    }()

    /// The app keeps a window until it is closed, and with it an editor that goes on listening to keys.
    isolated deinit {
        window.contentView = nil
        window.close()
    }

    /// Opens a file and makes its editor, without a place on screen.
    func editor(
        of text  : String,
        named name: String = "Notes.swift",
        in folder: ProjectFolder,
        isPreview: Bool = false,
        comments : CodeComments? = nil,
        glow     : HunkGlow? = nil
    ) async throws -> (document: EditorDocument, surface: CodeEditorSurface) {
        try folder.write(text, to: name)
        let document = EditorDocument(
            url      : folder.url(name),
            folder   : folder.root,
            files    : EditorFileStore(),
            isPreview: isPreview,
            comments : comments,
            glow     : glow
        )
        await document.open()
        let surface = CodeEditorSurface(
            document: document,
            style   : EditorStyle(theme: .graphite, appearance: .light, typography: .default),
            grammars: BundledGrammars()
        )
        document.attach(surface)
        return (document, surface)
    }

    @discardableResult
    func place(
        _ surface: CodeEditorSurface,
        width    : CGFloat = 420,
        beside neighbor: NSView? = nil,
        onEscape : (() -> Void)? = nil
    ) -> CodeEditorHost {
        let host = CodeEditorHost(surface)
        host.onEscape = onEscape
        let content = NSView(frame: CGRect(x: 0, y: 0, width: width, height: 300))
        host.frame       = content.bounds
        content.subviews = [host] + [neighbor].compactMap(\.self)
        window.contentView = content
        window.layoutIfNeeded()
        surface.canvas.layoutSubtreeIfNeeded()
        return host
    }

    /// Has other windows come over this one, or go.
    func cover(_ isCovered: Bool) {
        (window as? FrontWindow)?.isCovered = isCovered
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    }

    func key(_ character: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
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

    func escape() throws -> NSEvent { try key("\u{1b}", code: CodeEditorHost.escape) }

    /// By way of the app, as real ones come: what listens to its keys has them first.
    func press(_ character: String, _ modifiers: NSEvent.ModifierFlags = .command) throws {
        NSApplication.shared.sendEvent(try key(character, code: 0, modifiers: modifiers))
    }

    /// A special key, as ← or ⌦ is.
    func press(_ key: NSEvent.SpecialKey, _ modifiers: NSEvent.ModifierFlags = []) throws {
        try press(String(key.unicodeScalar), modifiers)
    }

    /// What the mouse does at a place in the text.
    func mouse(_ type: NSEvent.EventType, at point: CGPoint, times: Int = 1, in surface: CodeEditorSurface) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with         : type,
            location     : surface.canvas.convert(point, to: nil),
            modifierFlags: [],
            timestamp    : 0,
            windowNumber : window.windowNumber,
            context      : nil,
            eventNumber  : 0,
            clickCount   : times,
            pressure     : 1
        ))
    }

    /// Those that are asked first about every event have it, and then the text: a window that is not shown is given none.
    func click(at point: CGPoint, times: Int, in surface: CodeEditorSurface) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try mouse(type, at: point, times: times, in: surface)
            NSApplication.shared.sendEvent(event)
            if type == .leftMouseDown { surface.canvas.mouseDown(with: event) } else { surface.canvas.mouseUp(with: event) }
        }
    }

    /// Every view of a kind in the editor, from the first line to the last.
    func views<View: NSView>(_ type: View.Type, in surface: CodeEditorSurface) -> [View] {
        views(type, under: surface.view).sorted { place(of: $0, in: surface).minY < place(of: $1, in: surface).minY }
    }

    func views<View: NSView>(_ type: View.Type, under view: NSView) -> [View] {
        [view as? View].compactMap(\.self) + view.subviews.flatMap { views(type, under: $0) }
    }

    /// What there is to press in a view, as VoiceOver has it.
    func controls(_ role: NSAccessibility.Role, in view: () -> NSView) -> [AnyObject] {
        // SwiftUI tells of it only while somebody listens. Nothing else runs until nobody does again.
        func listen(_ isOn: Bool) {
            let set = NSSelectorFromString("accessibilitySetValue:forAttribute:")
            NSApplication.shared.perform(set, with: NSNumber(value: isOn), with: "AXEnhancedUserInterface")
        }
        func controls(in element: AnyObject) -> [AnyObject] {
            (element.accessibilityRole?() == role ? [element] : [])
                + (element.accessibilityChildren?() ?? []).flatMap { controls(in: $0 as AnyObject) }
        }
        listen(true)
        defer { listen(false) }
        return controls(in: view())
    }

    func place(of view: NSView, in surface: CodeEditorSurface) -> CGRect {
        surface.canvas.convert(view.bounds, from: view)
    }

    /// Where a line begins, counted from 1.
    func top(of line: Int, in surface: CodeEditorSurface) throws -> CGFloat {
        try #require(surface.frame(of: (line - 1)..<line)).minY
    }

    /// Where a line is under the top of what can be seen.
    func place(of line: Int, in surface: CodeEditorSurface) throws -> CGFloat {
        try #require(surface.frame(of: line..<(line + 1))).minY - surface.canvas.visibleRect.minY
    }

    func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !isDone() {
            try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
#endif
