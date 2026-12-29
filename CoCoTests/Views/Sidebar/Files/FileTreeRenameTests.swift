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

        await model.endRename(folder, to: "New")
        try await wait { session.tabs.allSatisfy { $0.file != nil } }
        #expect(session.tabs.map(\.name).sorted() == ["a.txt", "b.txt", "c.txt"])
        #expect(session.tabs.filter { $0.file?.path.contains("/New/") == true }.count == 2)
        #expect(session.active?.name == "c.txt")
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
            row: row, isSelected: false, onPress: {}, onGlance: {},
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
