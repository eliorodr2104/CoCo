#if os(macOS)
import SwiftUI

/// The menu of a file or a folder in the tree.
struct FileTreeContextMenu: View {

    let node    : FileTreeNode
    let model   : FileTreeMenuModel
    let onOpen  : () -> Void
    let onReveal: () -> Void

    private var url: URL { URL(filePath: node.path) }

    var body: some View {
        Group {
            opening
            Divider()
            managing
            Divider()
            Button("Reveal in Finder", systemImage: "folder", action: onReveal)
            Button("Copy Path", systemImage: "doc.on.clipboard") { model.copy(node.path) }
            Button("Copy Relative Path", systemImage: "document.on.document") {
                model.copy(FileTreeActions.relativePath(of: node.path, in: model.root))
            }
            git
        }
        .menuIcons()
    }

    @ViewBuilder
    private var opening: some View {
        if !node.isFolder {
            Button("Open in New Tab", systemImage: "plus.square.on.square", action: onOpen)
        }
        if let tab = model.tab(of: node) {
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab", systemImage: tab.isPinned ? "pin.slash" : "pin") { tab.isPinned.toggle() }
        }
        if let xcode = model.xcode {
            Button("Open in Xcode", systemImage: "hammer") { model.open(url, with: xcode) }
            if let project = model.xcodeProject {
                Button("Open Project in Xcode", systemImage: "wrench.and.screwdriver") { model.open(project, with: xcode) }
            }
        }
        Menu("Open With", systemImage: "arrow.up.forward.app") {
            // TextEdit takes no folder.
            ForEach(model.apps.filter { !node.isFolder || $0.name != "TextEdit" }) { app in
                Button(app.name, systemImage: "app") { model.open(url, with: app.url) }
            }
            Divider()
            Button("Default App", systemImage: "macwindow") { model.openWithDefault(url) }
        }
    }

    @ViewBuilder
    private var managing: some View {
        Button("New File", systemImage: "doc.badge.plus") { Task { await model.beginDraft(at: node, isFolder: false) } }
        Button("New Folder", systemImage: "folder.badge.plus") { Task { await model.beginDraft(at: node, isFolder: true) } }
        Button("Rename", systemImage: "pencil") { model.renaming = node.path }
        Button("Duplicate", systemImage: "plus.rectangle.on.rectangle") { Task { await model.duplicate(node) } }
        Button("Move to Trash", systemImage: "trash", role: .destructive) { Task { await model.trash(node) } }
    }

    @ViewBuilder
    private var git: some View {
        let changes = model.changes(at: node.path)
        if changes.any {
            Divider()
            Button("Show Changes in Details", systemImage: "plusminus") { model.showChanges(at: node.path) }
            if changes.canStage, !changes.hasConflicts {
                Button("Stage", systemImage: "plus.circle") { Task { await model.stage(node) } }
            }
            if changes.canUnstage {
                Button("Unstage", systemImage: "minus.circle") { Task { await model.unstage(node) } }
            }
            if changes.canDiscard {
                Button("Discard Changes…", systemImage: "arrow.uturn.backward", role: .destructive) {
                    Task { await model.discard(node) }
                }
            }
        }
    }
}
#endif
