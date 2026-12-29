#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// A name written in the tree, and what becomes of the tabs.
@MainActor
@Suite("Renaming in the file tree", .serialized, .timeLimit(.minutes(1)))
struct FileTreeRenameTests {

    private func node(_ path: String, isFolder: Bool = false) -> FileTreeNode {
        FileTreeNode(path: path, name: (path as NSString).lastPathComponent, isFolder: isFolder, isHidden: false)
    }

    @Test("A file's extension is left out of what is selected")
    func selection() {
        #expect(FileTreeRowView.selectedLength(of: node("/p/a.swift")) == 1)
        #expect(FileTreeRowView.selectedLength(of: node("/p/.env")) == 4)
        #expect(FileTreeRowView.selectedLength(of: node("/p/Dir.v2", isFolder: true)) == 6)
    }

    @Test("A draft's icon is of the extension written after the last dot")
    func draftIcon() {
        let plain = FileExtensionIcon.spec(forExtension: "")
        for name in ["", "main", "main.", ".", ".env", ".swift"] {
            #expect(FileTreeRowView.iconSpec(forName: name) == plain, "\(name)")
        }
        for (name, ext) in [("a.swift", "swift"), ("A.SWIFT ", "swift"), ("a.test.ts", "ts"), (".eslintrc.json", "json"), ("a.yml", "yml")] {
            #expect(FileTreeRowView.iconSpec(forName: name) == FileExtensionIcon.spec(forExtension: ext), "\(name)")
            #expect(FileTreeRowView.iconSpec(forName: name) != plain, "\(name)")
        }
    }

    @Test("The tabs under a renamed folder open again under it, and the one shown stays shown")
    func tabsFollow() async throws {
        let project = try ProjectFolder(["Old/a.txt": "a", "Old/b.txt": "b", "c.txt": "c"])
        let session = EditorSession(folder: project.root, files: EditorFileStore())
        let model   = FileTreeMenuModel(session: session, git: nil, onOpen: { _ in }, onShowChanges: { _ in }, onGitChanged: {})
        await session.tree.load()
        for name in ["Old/a.txt", "Old/b.txt", "c.txt"] {
            session.open(project.url(name))
        }
        try await wait { session.tabs.count == 3 && session.tabs.allSatisfy { $0.file != nil } }
        let folder = try #require(session.tree.rows.first { $0.node.name == "Old" }).node

        model.renaming = folder.path
        await model.endRename(folder, to: nil)
        #expect(model.renaming == nil && session.tabs.count == 3)

        let renaming = Task { await model.endRename(folder, to: "New") }
        await Task.yield()
        // Not the old name, while the tree is behind.
        #expect(model.path(of: folder).hasSuffix("/New") && model.isSwapping(folder.path))
        await renaming.value
        #expect(model.moving == nil)
        try await wait { session.tabs.allSatisfy { $0.file != nil } }
        #expect(session.tabs.map(\.name).sorted() == ["a.txt", "b.txt", "c.txt"])
        #expect(session.tabs.filter { $0.file?.path.contains("/New/") == true }.count == 2)
        #expect(session.active?.name == "c.txt")
    }

    @Test("The menu finds the tab of an open file, the only one too, and of no folder or closed file")
    func pinning() async throws {
        let project = try ProjectFolder(["Dir/a.txt": "a", "b.txt": "b"])
        let session = EditorSession(folder: project.root, files: EditorFileStore())
        let model   = FileTreeMenuModel(session: session, git: nil, onOpen: { _ in }, onShowChanges: { _ in }, onGitChanged: {})
        await session.tree.load()
        let folder = try #require(session.tree.rows.first { $0.node.name == "Dir" }).node
        let file   = try #require(session.tree.rows.first { $0.node.name == "b.txt" }).node
        #expect(model.tab(of: file) == nil)

        session.open(project.url("b.txt"))
        try await wait { session.active?.file != nil }
        let tab = try #require(model.tab(of: file))
        #expect(session.tabs.count == 1 && tab === session.active)
        #expect(model.tab(of: folder) == nil)

        // Pinned, it does not give way to the next file; unpinned, it does.
        tab.isPinned.toggle()
        session.open(project.url("Dir/a.txt"), isTransient: true)
        #expect(session.tabs.count == 2 && model.tab(of: file)?.isPinned == true)
        session.choose(tab.id)
        tab.isPinned.toggle()
        session.open(project.url("Dir/a.txt"), isTransient: true)
        #expect(model.tab(of: file)?.isPinned != true)
    }

    @Test("The row's field takes the keyboard with the name selected up to the extension")
    func field() async throws {
        let project = try ProjectFolder(["Notes.swift": ""])
        let session = EditorSession(folder: project.root, files: EditorFileStore())
        let model   = FileTreeMenuModel(session: session, git: nil, onOpen: { _ in }, onShowChanges: { _ in }, onGitChanged: {})
        await session.tree.load()
        let row     = try #require(session.tree.rows.first)

        let window = KeyWindow(contentRect: CGRect(x: -6000, y: -6000, width: 240, height: 40), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: FileTreeRowView(
            row: row, isSelected: false, onPress: {}, onSecondClick: {}, onGlance: {},
            menu: FileTreeContextMenu(node: row.node, model: model, onOpen: {}, onReveal: {})
        ))
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()

        model.renaming = row.node.path
        try await wait {
            window.contentView?.layoutSubtreeIfNeeded()
            return (window.firstResponder as? NSTextView)?.selectedRange() == NSRange(location: 0, length: 5)
        }
    }

    @Test("A draft is in an opened folder or beside a file, and makes nothing without a name")
    func drafting() async throws {
        let project = try ProjectFolder(["Dir/a.txt": "", "b.txt": ""])
        let session = EditorSession(folder: project.root, files: EditorFileStore())
        var opened  : [String] = []
        let model   = FileTreeMenuModel(session: session, git: nil, onOpen: { opened.append($0.lastPathComponent) }, onShowChanges: { _ in }, onGitChanged: {})
        await session.tree.load()
        let folder = try #require(session.tree.rows.first { $0.node.name == "Dir" }).node

        await model.beginDraft(at: folder, isFolder: false)
        try await wait { session.tree.rows.contains { $0.node.name == "a.txt" } }
        let inside = try #require(model.draftLine(in: session.tree.rows))
        #expect(inside.index == 1 && inside.row.depth == 1)
        await model.endRename(inside.row.node, to: nil)
        #expect(model.draft == nil && session.tree.rows.count == 3)

        let file = try #require(session.tree.rows.first { $0.node.name == "b.txt" }).node
        await model.beginDraft(at: file, isFolder: true)
        let beside = try #require(model.draftLine(in: session.tree.rows))
        #expect(beside.index == 3 && beside.row.depth == 0)
        await model.endRename(beside.row.node, to: "Sub")
        #expect(model.draft == nil && session.tree.rows.contains { $0.node.name == "Sub" && $0.node.isFolder })
        #expect(opened.isEmpty)
    }

    @Test("Return in the draft's field makes the file and opens it, and leaving it makes nothing")
    func returnMakes() async throws {
        let project = try ProjectFolder(["a.txt": ""])
        let session = EditorSession(folder: project.root, files: EditorFileStore())
        var opened  : [String] = []
        let model   = FileTreeMenuModel(session: session, git: nil, onOpen: { opened.append($0.lastPathComponent) }, onShowChanges: { _ in }, onGitChanged: {})
        await session.tree.load()
        let file    = try #require(session.tree.rows.first).node

        let window = KeyWindow(contentRect: CGRect(x: -6000, y: -6000, width: 240, height: 40), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: DraftRow(tree: session.tree, model: model))
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        // The row comes to a view that is on screen, as in the sidebar.
        await model.beginDraft(at: file, isFolder: false)
        try await wait {
            window.contentView?.layoutSubtreeIfNeeded()
            return window.firstResponder is NSTextView
        }
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.insertText("made.txt", replacementRange: editor.selectedRange())
        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        try await wait { opened == ["made.txt"] }
        #expect(FileManager.default.fileExists(atPath: project.url("made.txt").path(percentEncoded: false)))

        // Left by anything but Return, it makes nothing.
        await model.beginDraft(at: file, isFolder: false)
        try await wait {
            window.contentView?.layoutSubtreeIfNeeded()
            return (window.firstResponder as? NSTextView)?.string == ""
        }
        (window.firstResponder as? NSTextView)?.insertText("left.txt", replacementRange: NSRange(location: 0, length: 0))
        window.makeFirstResponder(nil)
        try await wait {
            window.contentView?.layoutSubtreeIfNeeded()
            return model.draft == nil
        }
        #expect(!FileManager.default.fileExists(atPath: project.url("left.txt").path(percentEncoded: false)))
    }

    private struct DraftRow: View {

        let tree : FileTreeModel
        let model: FileTreeMenuModel

        var body: some View {
            VStack {
                if let line = model.draftLine(in: tree.rows) {
                    FileTreeRowView(
                        row: line.row, isSelected: false, onPress: {}, onSecondClick: {}, onGlance: {},
                        menu: FileTreeContextMenu(node: line.row.node, model: model, onOpen: {}, onReveal: {})
                    )
                }
            }
            .frame(width: 240, height: 40)
        }
    }

    private final class KeyWindow: NSWindow {

        override var isKeyWindow : Bool { true }
        override var canBecomeKey: Bool { true }
    }

    private func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !isDone() {
            try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
#endif
