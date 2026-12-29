#if os(macOS)
import AppKit
import OSLog
import SwiftUI
import Testing
@testable import CoCo

/// The bars of glass over the editor and in its place, typed in as a person does.
@MainActor
@Suite("Editor palettes", .serialized, .timeLimit(.minutes(1)))
final class EditorPaletteTests: EditorBench {

    /// On screen, where nobody sees it: what fades in a window that is not is never gone.
    override init() {
        super.init()
        window.setFrameOrigin(CGPoint(x: -6000, y: -6000))
        window.orderFrontRegardless()
    }

    /// The field that is written in, if one is.
    private var field: NSTextView? {
        (window.firstResponder as? NSTextView).flatMap { $0.isFieldEditor ? $0 : nil }
    }

    /// A window that is not shown is laid out only when it is asked to.
    override func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        try await super.wait(sourceLocation: sourceLocation) {
            window.contentView?.layoutSubtreeIfNeeded()
            return isDone()
        }
    }

    private func type(_ words: String) throws {
        let field = try #require(field)
        field.insertText(words, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
    }

    private func press(code: UInt16, _ character: String) throws {
        window.sendEvent(try key(character, code: code))
    }

    private func pressReturn() throws { try press(code: 36, "\r") }
    private func pressDown() throws { try press(code: 125, String(NSEvent.SpecialKey.downArrow.unicodeScalar)) }
    private func pressEscape() throws { window.sendEvent(try escape()) }

    private func pause(_ steps: Int = 15) async throws {
        for _ in 0..<steps {
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test("A line is gone to with Return, one the file has not is refused, and Esc gives the keyboard back")
    func goesToALine() async throws {
        let folder   = try ProjectFolder(["a.txt": "one\ntwo\nthree\n"])
        let document = EditorDocument(url: folder.url("a.txt"), folder: folder.root, files: EditorFileStore())
        await document.open()
        document.takeKeyboard()
        window.contentView = NSHostingView(rootView: EditorDocumentView(document: document, onOpen: { _ in }))
        try await wait { document.hasKeyboard }

        document.lineRequest = UUID()
        try await wait { self.field != nil }
        try await pause()
        try type("9")
        try await pause()
        try pressReturn()
        try await pause()
        #expect(document.lineRequest != nil && field != nil)

        try type("3:3")
        try await pause()
        try pressReturn()
        try await wait { document.lineRequest == nil && document.hasKeyboard }
        #expect(document.surface?.selection == NSRange(location: 10, length: 0))

        // Asked for again while it still fades, and once it is gone.
        for steps in [5, 40] {
            try await pause(steps)
            document.lineRequest = UUID()
            try await wait { self.field != nil }
            #expect(field?.string.isEmpty == true)
            try await pause()
            #expect(document.lineRequest != nil && field != nil)
            try pressEscape()
            try await wait { document.lineRequest == nil && document.hasKeyboard }
            #expect(document.surface?.selection == NSRange(location: 10, length: 0))
        }
    }

    @Test("With no file open one is searched for, taken with the arrows, and offered again once it is closed")
    func opensQuickly() async throws {
        let folder    = try ProjectFolder(["Note.txt": "", "In/Notebook.txt": "", "Other.txt": ""])
        let workspace = EditorWorkspace(files: EditorFileStore())
        workspace.show(folder.root)
        let session   = try #require(workspace.session)
        window.contentView = NSHostingView(
            rootView: EditorPane(editor: workspace, onChooseFolder: {}, onOpen: { _ in }, onReveal: { _ in })
        )
        try await wait { self.field != nil }
        try await pause()

        try type("note")
        try await pause(50)
        try pressDown()
        try await pause()
        try pressReturn()
        try await wait { session.active?.phase == .open && session.recents.count == 1 }
        #expect(session.active?.name == "Notebook.txt")
        // The sidebar's own search is another one.
        #expect(session.tree.query.isEmpty)
        #expect(session.suggestions.map(\.name) == ["Note.txt", "Other.txt"])

        await session.closeAll()
        try await wait { self.field != nil }
        try await pause()
        try type("x")
        try await pause()
        try pressEscape()
        try await pause()
        #expect(field?.string.isEmpty == true)
        try pressReturn()
        try await wait { session.active?.phase == .open }
        #expect(session.active?.name == "Notebook.txt")

        await session.closeAll()
        try await wait { self.field != nil }
        try pressEscape()
        try await wait { self.field == nil }
    }

    @Test("The arrows bring what they choose into sight, and other words begin at the top of what is found again")
    func scrollsToTheChosen() async throws {
        let files     = (10..<50).map { "Note\($0).txt" }
        let folder    = try ProjectFolder(Dictionary(uniqueKeysWithValues: files.map { ($0, "") }))
        let workspace = EditorWorkspace(files: EditorFileStore())
        workspace.show(folder.root)
        let session   = try #require(workspace.session)
        window.contentView = NSHostingView(
            rootView: EditorPane(editor: workspace, onChooseFolder: {}, onOpen: { _ in }, onReveal: { _ in })
        )
        try await wait { self.field != nil }
        try await pause()
        let content = try #require(window.contentView)
        /// How far down the list is, while there is more of it than can be seen.
        func offset() -> CGFloat? {
            views(NSScrollView.self, under: content)
                .first { ($0.documentView?.frame.height ?? 0) > $0.frame.height + 1 && $0.frame.height > SpotlightRow.height }?
                .contentView.bounds.minY
        }

        try type("note")
        try await wait { offset() == 0 }
        for _ in 0..<20 {
            try pressDown()
            try await pause(1)
        }
        // The 21st of them, with eight in sight.
        try await wait { (offset() ?? 0) >= 13 * SpotlightRow.height - 1 }
        try type("note1")
        try await wait { (offset() ?? 0) <= 1 }
        try type("note")
        try await pause(50)
        for _ in 0..<20 { try pressDown() }
        try await pause()
        try pressReturn()
        try await wait { session.active?.phase == .open }
        #expect(session.active?.name == "Note30.txt")
    }

    @Test("A project nothing was opened of yet offers where to begin, and Return takes the first of it")
    func suggests() async throws {
        let folder    = try ProjectFolder(["Sources/MyApp.swift": "", "README.md": ""])
        let workspace = EditorWorkspace(files: EditorFileStore())
        workspace.show(folder.root)
        let session   = try #require(workspace.session)
        // It is there before the files are gone to.
        try await wait { session.suggestions.map(\.name) == ["README.md", "MyApp.swift"] }
        window.contentView = NSHostingView(
            rootView: EditorPane(editor: workspace, onChooseFolder: {}, onOpen: { _ in }, onReveal: { _ in })
        )
        try await wait { self.field != nil }
        try await pause()
        try pressReturn()
        try await wait { session.active?.phase == .open }
        #expect(session.active?.name == "README.md")
    }

    @Test("In the app's own window AppKit takes the height of the field of Go to Line as it comes and goes")
    func keepsItsHeight() async throws {
        let project = try ProjectFolder(["a.txt": "one\ntwo\n"])
        let bench   = ShellBench(engine: BenchTerminalEngine(home: project.base))
        ShellBench.openChat(in: project.root, of: bench.model)
        bench.window.orderFrontRegardless()
        try await bench.rest()
        bench.model.openInEditor(project.url("a.txt"))
        try await bench.wait { bench.model.editor.session?.active?.phase == .open }
        try await bench.rest()

        let document = try #require(bench.model.editor.session?.active)
        for _ in 0..<3 {
            document.lineRequest = UUID()
            try await bench.wait { (bench.window.firstResponder as? NSTextView)?.isFieldEditor == true }
            try await bench.rest()
            document.lineRequest = nil
            try await bench.rest()
        }
        let refused = try OSLogStore(scope: .currentProcessIdentifier).getEntries(
            matching: NSPredicate(format: "composedMessage CONTAINS 'PlatformTextFieldAdaptor' AND composedMessage CONTAINS 'maximum length'")
        )
        #expect(refused.map(\.composedMessage).isEmpty)
        await bench.close()
    }
}
#endif
