#if os(macOS)
import AppKit
import Observation

/// What the file tree's menu knows, Git and the apps there are, and what happens when something is chosen in it.
@Observable
@MainActor
final class FileTreeMenuModel {

    struct App: Identifiable, Equatable {
        let name: String
        let url : URL
        var id  : URL { url }
    }

    /// What Git says of a file or of all in a folder.
    struct Changes: Equatable {
        var any          = false
        var canStage     = false
        var canUnstage   = false
        var canDiscard   = false
        var hasConflicts = false
    }

    /// A file or a folder that is being named in the tree, and is not there yet.
    struct Draft: Equatable {
        /// What its row is of. Its path is only its own, and in the folder it is to be made in.
        let node   : FileTreeNode
        /// The path of the row it is under.
        let anchor : String
        /// Where it was made, once it was.
        var created: String?
    }

    /// A rename that the tree does not show yet.
    struct Move: Equatable {
        let from: String
        let to  : String
    }

    private static let editors = [
        ("Xcode", "com.apple.dt.Xcode"),
        ("Visual Studio Code", "com.microsoft.VSCode"),
        ("Cursor", "com.todesktop.230313mzl4w4u92"),
        ("Zed", "dev.zed.Zed"),
        ("TextEdit", "com.apple.TextEdit"),
    ]

    private(set) var xcode       : URL?
    private(set) var apps        : [App] = []
    private(set) var xcodeProject: URL?

    /// The path of the row whose name is being written.
    var renaming: String?

    private(set) var draft : Draft?
    private(set) var moving: Move?

    private var workspace: GitWorkspace?
    /// The repository's root with every link followed, as the tree's paths are.
    private var repository = ""
    private var entries: [GitOutputParser.StatusEntry] = []
    /// What Git says, by each changed file and each folder over it: a menu is made for every row on screen.
    private var byPath: [String: Changes] = [:]
    /// New folders that are not listed file by file, with the slash they end in.
    private var newFolders: [String] = []

    @ObservationIgnored
    private var isRefreshing = false

    private let session      : EditorSession
    private let git          : GitWorkspaceService?
    private let onOpen       : (URL) -> Void
    private let onShowChanges: (String) -> Void
    private let onGitChanged : () -> Void

    init(
        session      : EditorSession,
        git          : GitWorkspaceService?,
        onOpen       : @escaping (URL) -> Void,
        onShowChanges: @escaping (String) -> Void,
        onGitChanged : @escaping () -> Void
    ) {
        self.session       = session
        self.git           = git
        self.onOpen        = onOpen
        self.onShowChanges = onShowChanges
        self.onGitChanged  = onGitChanged
    }

    private var tree: FileTreeModel { session.tree }

    /// A menu is made at once, so what it shows is read ahead of it.
    func refresh() async {
        guard !isRefreshing else { return }

        isRefreshing = true
        defer { isRefreshing = false }

        xcode = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.dt.Xcode")
        apps  = Self.editors.compactMap { name, id in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { App(name: name, url: $0) }
        }
        xcodeProject = await FileTreeActions.xcodeProject(in: session.folder)

        guard let git, let found = try? await git.inspect(at: session.folder),
              let status = try? await git.status(in: found.rootURL)
        else {
            workspace = nil
            entries   = []
            sumUp()
            return
        }
        workspace  = found
        repository = RealPath.of(found.rootURL.path(percentEncoded: false)) ?? found.rootURL.path
        entries    = status.snapshot.entries
        sumUp()
    }

    // MARK: Git

    private func entries(at path: String) -> [GitOutputParser.StatusEntry] {
        entries.filter { entry in
            let full = "\(repository)/\(entry.path)"
            // A new folder that is not listed file by file ends in a slash, and has all that is in it.
            return full == path || full.hasPrefix("\(path)/") || full.hasSuffix("/") && "\(path)/".hasPrefix(full)
        }
    }

    func changes(at path: String) -> Changes {
        if let known = byPath[path] { return known }

        // All in a new folder is new.
        return newFolders.contains { "\(path)/".hasPrefix($0) } ? Changes(any: true, canStage: true) : Changes()
    }

    private func sumUp() {
        var byPath: [String: Changes] = [:]
        var newFolders: [String] = []
        let unchanged = UInt8(ascii: ".")
        for entry in entries {
            var path = "\(repository)/\(entry.path)"
            if path.hasSuffix("/") {
                newFolders.append(path)
                path.removeLast()
            }
            while path.count > repository.count {
                var changes = byPath[path] ?? Changes()
                changes.any = true
                if entry.isConflicted {
                    changes.hasConflicts = true
                } else {
                    if entry.worktreeCode != unchanged { changes.canStage = true }
                    if entry.worktreeCode != unchanged, !entry.isUntracked { changes.canDiscard = true }
                    if entry.indexCode != unchanged { changes.canUnstage = true }
                }
                byPath[path] = changes
                path = (path as NSString).deletingLastPathComponent
            }
        }
        if self.byPath != byPath { self.byPath = byPath }
        if self.newFolders != newFolders { self.newFolders = newFolders }
    }

    func showChanges(at path: String) {
        guard let first = entries(at: path).first else { return }

        onShowChanges(first.path)
    }

    func stage(_ node: FileTreeNode) async {
        await runGit(on: node) { git, paths, workspace throws(GitError) in try await git.stage(paths, in: workspace) }
    }

    func unstage(_ node: FileTreeNode) async {
        await runGit(on: node) { git, paths, workspace throws(GitError) in try await git.unstage(paths, in: workspace) }
    }

    func discard(_ node: FileTreeNode) async {
        guard confirm(
            "Discard changes in “\(node.name)”?",
            "What is not staged is lost. This cannot be undone.",
            button: "Discard Changes"
        ) else { return }

        await runGit(on: node) { git, paths, workspace throws(GitError) in try await git.discard(paths, in: workspace) }
    }

    private func runGit(
        on node  : FileTreeNode,
        _ command: (GitWorkspaceService, [String], GitWorkspace) async throws(GitError) -> Void
    ) async {
        guard let git, let workspace else { return }

        var paths = [FileTreeActions.relativePath(of: node.path, in: repository)]
        // A rename is of two names.
        paths += entries(at: node.path).compactMap(\.oldPath)
        do {
            // Git is to see what was typed, and what is typed is not to be written over what Git did.
            try await save(under: node.path)
            try await command(git, paths, workspace)
        } catch {
            report(error)
        }
        await refresh()
        await tree.load()
        onGitChanged()
    }

    // MARK: Files

    /// Puts a row to be named under `node`: in it for a folder, which opens, and beside it for a file.
    func beginDraft(at node: FileTreeNode, isFolder: Bool) async {
        // What was searched for has no folders to be in.
        if !tree.query.isEmpty {
            tree.query = ""
            await tree.reveal(node.path)
        }
        if node.isFolder, !tree.expanded.contains(node.path) { tree.toggle(node) }
        let parent = node.isFolder ? node.path : (node.path as NSString).deletingLastPathComponent
        let path   = "\(parent)/\0\(UUID().uuidString)"
        draft = Draft(node: FileTreeNode(path: path, name: "", isFolder: isFolder, isHidden: false), anchor: node.path)
    }

    /// Where the row of the draft goes among `rows`, until what it named is one of them.
    func draftLine(in rows: [FileTreeRow]) -> (index: Int, row: FileTreeRow)? {
        guard let draft, let at = rows.firstIndex(where: { $0.node.path == draft.anchor }),
              !rows.contains(where: { $0.node.path == draft.created })
        else { return nil }

        let anchor = rows[at]
        var trunks = anchor.trunks
        if anchor.node.isFolder { trunks.append(at + 1 < rows.count && rows[at + 1].depth > anchor.depth) }
        return (at + 1, FileTreeRow(node: draft.node, trunks: trunks, isExpanded: false))
    }

    /// The path a row is to show: its new one while the tree is behind a rename.
    func path(of node: FileTreeNode) -> String {
        moving?.from == node.path ? moving?.to ?? node.path : node.path
    }

    /// Whether a row takes the place of another, or gives its own up, which is not to be faded.
    func isSwapping(_ path: String) -> Bool {
        path == renaming || path == moving?.from || path == moving?.to || path == draft?.node.path || path == draft?.created
    }

    /// The field of `node` is done; a nil name leaves it as it was, or makes nothing of a draft.
    func endRename(_ node: FileTreeNode, to name: String?) async {
        if let draft, draft.node.path == node.path {
            await endDraft(draft, to: name)
            return
        }
        // Another row may have its field by now.
        if renaming == node.path { renaming = nil }
        guard let name else { return }

        // The row has the new name from the moment the field is gone.
        if let shown = try? FileTreeActions.validated(name) {
            moving = Move(from: node.path, to: "\((node.path as NSString).deletingLastPathComponent)/\(shown)")
        }
        defer { if moving?.from == node.path { moving = nil } }
        do {
            try await save(under: node.path)
            let new = try FileTreeActions.rename(URL(filePath: node.path), to: name)
            guard new.path != node.path else { return }

            // Their tabs open again under the new name. Nothing is awaited in between, for no click to come first.
            let active = session.activeID
            let moved  = session.tabs.filter { isUnder($0, node.path) }
                .map { (id: $0.id, path: $0.file?.path ?? $0.path, isPinned: $0.isPinned) }
            closeTabs(under: node.path)
            for tab in moved.filter({ $0.id != active }) + moved.filter({ $0.id == active }) {
                let url = URL(filePath: new.path + tab.path.dropFirst(node.path.count))
                session.open(url, isTransient: false)
                if tab.isPinned, let reopened = session.tabs.first(where: { $0.id == session.activeID }) {
                    reopened.isPinned = true
                }
            }
            if let active, session.tabs.contains(where: { $0.id == active }) { session.choose(active) }
            await tree.load()
            if !moved.contains(where: { $0.id == active }) { await tree.reveal(new.path) }
        } catch {
            moving = nil
            report(error)
        }
    }

    private func endDraft(_ ended: Draft, to name: String?) async {
        guard let name else {
            draft = nil
            return
        }

        let folder = (ended.node.path as NSString).deletingLastPathComponent
        do {
            let url = ended.node.isFolder
                ? try FileTreeActions.newFolder(named: name, in: URL(filePath: folder))
                : try FileTreeActions.newFile(named: name, in: URL(filePath: folder))
            // The field stays until the tree has the row that takes its place.
            let made = "\(folder)/\(url.lastPathComponent)"
            draft?.created = made
            await tree.load()
            // One that is hidden has no row to wait for.
            if draft?.node == ended.node { draft = nil }
            if ended.node.isFolder { await tree.reveal(made) } else { onOpen(url) }
        } catch {
            if draft?.node == ended.node { draft = nil }
            report(error)
        }
    }

    func duplicate(_ node: FileTreeNode) async {
        do {
            try await save(under: node.path)
            let copy = try await FileTreeActions.duplicate(URL(filePath: node.path), isFolder: node.isFolder)
            await tree.load()
            await tree.reveal(copy.path)
        } catch {
            report(error)
        }
    }

    func trash(_ node: FileTreeNode) async {
        let url = URL(filePath: node.path)
        if FileTreeActions.needsConfirmation(url, isFolder: node.isFolder) {
            guard confirm("Move “\(node.name)” to the Trash?", "You can put it back from the Trash.", button: "Move to Trash")
            else { return }
        }
        do {
            try await save(under: node.path)
            try await FileTreeActions.trash(url)
            closeTabs(under: node.path)
        } catch {
            report(error)
        }
        await tree.load()
    }

    /// The tab a file is open in, for the menu to pin. It may be the only one, which has no tab bar to do that in.
    func tab(of node: FileTreeNode) -> EditorDocument? {
        node.isFolder ? nil : session.tabs.first { isUnder($0, node.path) }
    }

    private func isUnder(_ tab: EditorDocument, _ path: String) -> Bool {
        let file = tab.file?.path ?? tab.path
        return file == path || file.hasPrefix("\(path)/")
    }

    /// Nothing is moved or taken back while a tab under it has text that could not be written.
    private func save(under path: String) async throws(FileTreeActionError) {
        for tab in session.unsaved where isUnder(tab, path) {
            await tab.save()
            if tab.isUnsaved { throw .unsaved(tab.name) }
        }
    }

    /// Their files are no longer there, and they are not to write them again.
    private func closeTabs(under path: String) {
        for tab in session.tabs where isUnder(tab, path) { session.discard(tab.id) }
    }

    // MARK: Elsewhere

    func open(_ url: URL, with app: URL) {
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    /// A file that opening could run is only shown in the Finder.
    func openWithDefault(_ url: URL) {
        SystemWorkspaceOpening().open(url)
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    var root: String { tree.root }

    // MARK: Asking

    private func confirm(_ title: String, _ message: String, button: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: button).hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func report(_ error: any Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "That could not be done"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
#endif
