#if os(macOS)
import Foundation
import Observation

/// The files of a project as a tree. A folder is read when it is opened, and again when the system says it changed.
@Observable
@MainActor
final class FileTreeModel {

    enum Phase: Hashable {
        case reading
        case ready
        /// There is no folder where the project's was.
        case missing
    }

    // ponytail: each watch keeps a file open, of the 256 an app may have. Folders opened past these are read again as they
    // are opened and as the app comes to the front. FSEvents for the whole project if that is ever felt.
    private static let watchLimit = 64

    let folder: URL

    private(set) var phase: Phase = .reading

    /// The project's folder, with every link in it followed.
    private(set) var root = ""

    /// What is on screen, from the top.
    private(set) var rows: [FileTreeRow] = []

    /// What was found, while something is searched for; nil before the first answer and when nothing is.
    private(set) var results: [FileSearchResult]?

    private(set) var expanded: Set<String> = []

    /// A file that is to be brought into sight.
    private(set) var revealed: String?

    /// How far down the list is, for when it is on screen again.
    @ObservationIgnored
    var offset: CGFloat = 0

    var showsHidden = false {
        didSet {
            guard showsHidden != oldValue else { return }

            flatten()
            index = nil
            if !query.isEmpty { search() }
        }
    }

    var query = "" {
        didSet {
            guard query != oldValue else { return }

            search()
        }
    }

    @ObservationIgnored
    private var children: [String: [FileTreeNode]] = [:]

    @ObservationIgnored
    private var watches: [String: FileWatch] = [:]

    /// Whether somebody looks at the tree.
    @ObservationIgnored
    private var isAwake = false

    /// A file to go to as soon as the folders are known.
    @ObservationIgnored
    private var awaited: String?

    /// Folders something happened in since they were read.
    @ObservationIgnored
    private var changed: Set<String> = []

    @ObservationIgnored
    private var refreshing: Task<Void, Never>?

    @ObservationIgnored
    private var searching: Task<Void, Never>?

    /// Every file, for as long as something is searched for.
    @ObservationIgnored
    private var index: Task<[FileSearchResult], Never>?

    init(folder: URL) {
        self.folder = folder
    }

    isolated deinit {
        refreshing?.cancel()
        searching?.cancel()
        index?.cancel()
    }

    // MARK: Folders

    /// Reads the project's own folder, and the open ones again.
    func load() async {
        isAwake  = true
        let path = folder.path(percentEncoded: false)
        guard let place = await Self.realPath(of: path) else {
            root     = ""
            children = [:]
            watches  = [:]
            phase    = .missing
            flatten()
            return
        }

        if place != root {
            root     = place
            children = [:]
            watches  = [:]
            expanded = []
        }
        await read(root)
        for folder in expanded.sorted() { await read(folder) }
        index = nil
        phase = children[root] == nil ? .missing : .ready
        if !query.isEmpty { search() }
        if let awaited {
            self.awaited = nil
            await reveal(awaited)
        }
    }

    /// Nobody looks at the tree: it is not kept up to date until it is loaded again.
    func rest() {
        isAwake = false
        watches = [:]
    }

    func toggle(_ node: FileTreeNode) {
        guard node.isFolder else { return }

        if expanded.remove(node.path) != nil {
            // What was known of it is shown at once the next time, and looked at again.
            watches = watches.filter { !RealPath.isInside($0.key, node.path) }
            flatten()
        } else {
            expanded.insert(node.path)
            flatten()
            // Those in it that were open before are again.
            let opened = expanded.filter { RealPath.isInside($0, node.path) }.sorted()
            Task {
                for folder in opened { await read(folder) }
            }
        }
    }

    /// Opens the folders a file is in and has the tree go to it, once it is there.
    func reveal(_ path: String) async {
        guard phase != .reading else {
            awaited = path
            return
        }
        guard phase == .ready, RealPath.isInside(path, root), path != root else { return }

        var folders: [String] = []
        var folder = (path as NSString).deletingLastPathComponent
        while folder != root, RealPath.isInside(folder, root) {
            folders.append(folder)
            folder = (folder as NSString).deletingLastPathComponent
        }
        for folder in folders.reversed() where expanded.insert(folder).inserted { await read(folder) }
        revealed = path
    }

    /// The file is in sight.
    func finishReveal() {
        revealed = nil
    }

    private func read(_ folder: String) async {
        // Before it is read, for nothing to be missed in between.
        await watch(folder)
        let nodes = await FileTreeReader.children(of: folder, in: root)
        guard folder == root || expanded.contains(folder) else { return }

        guard let nodes else {
            expanded.remove(folder)
            watches[folder]  = nil
            children[folder] = nil
            flatten()
            return
        }
        guard children[folder] != nodes else { return }

        children[folder] = nodes
        flatten()
    }

    private func watch(_ folder: String) async {
        guard isAwake, watches[folder] == nil, watches.count < Self.watchLimit else { return }

        let watch = await Self.watch(folder) { [weak self] in
            Task { @MainActor [weak self] in self?.noteChange(in: folder) }
        }
        if isAwake { watches[folder] = watch }
    }

    private func noteChange(in folder: String) {
        changed.insert(folder)
        guard refreshing == nil else { return }

        // Many files are often written at once.
        refreshing = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }

            await self?.readChanged()
        }
    }

    private func readChanged() async {
        let folders = changed
        changed     = []
        refreshing  = nil
        index       = nil
        for folder in folders.sorted() where folder == root || expanded.contains(folder) {
            // One that was put in the place of another is to be watched anew.
            watches[folder] = nil
            await read(folder)
        }
        if children[root] == nil { phase = .missing }
        if !query.isEmpty { search() }
    }

    private func flatten() {
        var rows: [FileTreeRow] = []
        func add(_ folder: String, _ outer: [Bool]) {
            let nodes = (children[folder] ?? []).filter { showsHidden || !$0.isHidden }
            for (index, node) in nodes.enumerated() {
                // The project's own folder has no line.
                let trunks     = folder == root ? [] : outer + [index < nodes.count - 1]
                let isExpanded = node.isFolder && expanded.contains(node.path)
                rows.append(FileTreeRow(node: node, trunks: trunks, isExpanded: isExpanded))
                if isExpanded { add(node.path, trunks) }
            }
        }
        add(root, [])
        if self.rows != rows { self.rows = rows }
    }

    // MARK: Search

    private func search() {
        searching?.cancel()
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, phase == .ready else {
            results = nil
            index?.cancel()
            index = nil
            return
        }

        let files = index ?? Task { [root, showsHidden] in
            await FileTreeReader.files(in: root, includesHidden: showsHidden)
        }
        index     = files
        searching = Task { [weak self] in
            let all   = await files.value
            guard !Task.isCancelled else { return }

            let found = await FileTreeReader.matches(of: words, among: all)
            guard !Task.isCancelled else { return }

            self?.results = found
        }
    }

    // MARK: The disk

    @concurrent
    private nonisolated static func realPath(of path: String) async -> String? {
        RealPath.of(path)
    }

    @concurrent
    private nonisolated static func watch(
        _ folder: String,
        onChange: @escaping @Sendable () -> Void
    ) async -> FileWatch? {
        FileWatch(URL(filePath: folder), onChange: onChange)
    }
}
#endif
