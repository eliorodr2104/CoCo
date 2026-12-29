#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The name of a project, written in the sidebar of a window that is on no screen.
@MainActor
@Suite("Renaming a project", .serialized, .timeLimit(.minutes(1)))
struct SidebarProjectRenameTests {

    private let sidebar = SidebarViewModel(projects: SidebarSamples.projects().prefix(3).map { project in
        var project = project
        project.threads = Array(project.threads.prefix(2))
        return project
    })

    private var project: SidebarProject { sidebar.projects[0] }

    // MARK: What it does

    @Test("A name is kept without the space around it, and an empty or unchanged one changes nothing", arguments: [
        ("  Kitchen \n", "Kitchen"), ("", "CoCo App"), (" \n\t ", "CoCo App"), ("CoCo App", "CoCo App"),
    ])
    func names(text: String, expected: String) {
        var saves = 0
        sidebar.onStateChanged = { saves += 1 }
        let before = project
        sidebar.beginRenaming(project.id)
        sidebar.endRenaming(project.id, as: text)
        #expect(sidebar.renamingProjectID == nil)
        #expect(project.name == expected && saves == (expected == before.name ? 0 : 1))
        #expect(project.id == before.id && project.threads == before.threads)
    }

    @Test("Cancelled it changes nothing, one project is written at a time, and one that is not there is not")
    func states() {
        sidebar.beginRenaming(UUID())
        #expect(sidebar.renamingProjectID == nil)

        sidebar.beginRenaming(project.id)
        sidebar.beginRenaming(sidebar.projects[1].id)
        // The first field goes after the second is there.
        sidebar.endRenaming(project.id, as: "First")
        #expect(project.name == "First" && sidebar.renamingProjectID == sidebar.projects[1].id)
        sidebar.endRenaming(sidebar.projects[1].id, as: nil)
        #expect(sidebar.renamingProjectID == nil && sidebar.projects[1].name == "Backend Sync")
    }

    // MARK: The field

    /// In front as far as it knows, or no field in it would take the keyboard.
    private final class FrontWindow: NSWindow {

        override var isKeyWindow : Bool { true }
        override var canBecomeKey: Bool { true }
    }

    private func show() -> NSWindow {
        let window = FrontWindow(contentRect: CGRect(x: -6000, y: -6000, width: 272, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SidebarView(viewModel: sidebar, onNewChat: {}))
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        return window
    }

    private func wait(in window: NSWindow, sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(2)
        while !isDone() {
            try #require(ContinuousClock.now < end, "Nothing came of it: \(String(describing: window.firstResponder)) \((window.firstResponder as? NSTextView)?.string ?? "-") renaming \(sidebar.renamingProjectID == project.id)", sourceLocation: sourceLocation)
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// The words being written, once they have the keyboard.
    private func editor(in window: NSWindow) async throws -> NSTextView {
        try await wait(in: window) { (window.firstResponder as? NSTextView)?.string == project.name }
        return try #require(window.firstResponder as? NSTextView)
    }

    /// Through the app, as a real one: Escape is seen before it gets to the window.
    private func press(_ characters: String, code: UInt16, in window: NSWindow) throws {
        NSApp.sendEvent(try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: code
        )))
    }

    private func click(
        _ types : [NSEvent.EventType] = [.leftMouseDown, .leftMouseUp],
        at point: CGPoint,
        in window: NSWindow
    ) throws {
        for type in types {
            NSApp.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )))
        }
    }

    /// On the name in the header of a project.
    private func place(of project: UUID, in window: NSWindow) throws -> CGPoint {
        let row = try #require(sidebar.rows.first { $0.id == project })
        let top = 8 + SidebarMetrics.controlHeight + 12 + (window.contentView?.safeAreaInsets.top ?? 0)
        return CGPoint(x: 70, y: 500 - top - row.anchorY)
    }

    @Test("A click on the name folds the project, and one that became a deep press does not")
    func deepPressDoesNotFold() async throws {
        let window = show()
        defer { window.close() }
        let point = try place(of: project.id, in: window)
        try click(at: point, in: window)
        try await wait(in: window) { !sidebar.isExpanded(project.id) }
        try click(at: point, in: window)
        try await wait(in: window) { sidebar.isExpanded(project.id) }

        // What a deep press does while the button is down.
        try click([.leftMouseDown], at: point, in: window)
        sidebar.beginRenaming(project.id)
        let editor = try await editor(in: window)
        try click([.leftMouseUp], at: point, in: window)
        try await Task.sleep(for: .milliseconds(100))
        #expect(sidebar.isExpanded(project.id) && sidebar.renamingProjectID == project.id)
        #expect(window.firstResponder === editor && editor.selectedRange().length == 8)
    }

    @Test("The field has the keyboard and all of the name selected, and Return keeps what is written")
    func returnKeeps() async throws {
        let window = show()
        defer { window.close() }
        sidebar.beginRenaming(project.id)
        let editor = try await editor(in: window)
        #expect(editor.selectedRange() == NSRange(location: 0, length: 8))

        editor.insertText("Kitchen", replacementRange: editor.selectedRange())
        editor.insertNewline(nil)
        try await wait(in: window) { sidebar.renamingProjectID == nil }
        #expect(project.name == "Kitchen")
        #expect(sidebar.isExpanded(project.id))
    }

    @Test("Escape gives the name back")
    func escapeCancels() async throws {
        let window = show()
        defer { window.close() }
        sidebar.beginRenaming(project.id)
        let editor = try await editor(in: window)
        editor.insertText("Kitchen", replacementRange: editor.selectedRange())
        try press("\u{1b}", code: 53, in: window)
        try await wait(in: window) { sidebar.renamingProjectID == nil }
        #expect(project.name == "CoCo App")
    }

    @Test("A click elsewhere keeps the name, and still does what it does", arguments: ["Kitchen", "  "])
    func clickKeeps(text: String) async throws {
        let window = show()
        defer { window.close() }
        sidebar.beginRenaming(project.id)
        let editor = try await editor(in: window)
        editor.insertText(text, replacementRange: editor.selectedRange())

        let second = sidebar.projects[1].id
        try click(at: place(of: second, in: window), in: window)
        try await wait(in: window) { sidebar.renamingProjectID == nil }
        #expect(project.name == (text == "Kitchen" ? "Kitchen" : "CoCo App"))
        try await wait(in: window) { !sidebar.isExpanded(second) }
    }

    @Test("Folded away in the middle of a name, it is kept")
    func goneKeeps() async throws {
        let window = show()
        defer { window.close() }
        sidebar.beginRenaming(project.id)
        let editor = try await editor(in: window)
        editor.insertText("Kitchen", replacementRange: editor.selectedRange())
        window.contentView = NSView()
        try await wait(in: window) { sidebar.renamingProjectID == nil }
        #expect(project.name == "Kitchen")
    }
}
#endif
