import Foundation

/// Lists the folders of a project, away from the main actor.
nonisolated enum FileTreeReader {

    /// Made by tools, by the thousand, and never read by a person.
    static let noise: Set<String> = [".git", ".build", "DerivedData", "node_modules", ".DS_Store"]

    // ponytail: a project with more files than this is searched only so far. An index kept up to date when it shows.
    static let searchLimit = 60_000

    /// What is in a folder, the folders first, in the order the Finder has names. Nil when it is not there, or not in
    /// the project.
    @concurrent
    static func children(
        of folder: String,
        in root  : String
    ) async -> [FileTreeNode]? {
        guard let place = RealPath.of(folder), RealPath.isInside(place, root), let nodes = entries(of: folder, in: root) else { return nil }

        return nodes.sorted { one, other in
            guard one.isFolder == other.isFolder else { return one.isFolder }

            return one.name.localizedStandardCompare(other.name) == .orderedAscending
        }
    }

    /// Every file of the project, without going through a link. Empty when it was called off.
    @concurrent
    static func files(
        in root       : String,
        includesHidden: Bool
    ) async -> [FileSearchResult] {
        var files  : [FileSearchResult] = []
        var pending = [root]
        while let folder = pending.popLast(), files.count < searchLimit {
            guard !Task.isCancelled else { return [] }

            let relative = folder == root ? "" : String(folder.dropFirst(root.count + 1))
            for node in entries(of: folder, in: root, followsLinks: false) ?? [] where includesHidden || !node.isHidden {
                if node.isFolder {
                    pending.append(node.path)
                } else {
                    files.append(FileSearchResult(node: node, folder: relative))
                }
            }
        }
        return files
    }

    /// Those whose name has the words, or whose path does when there is a `/` in them. The closest names come first.
    @concurrent
    static func matches(
        of query   : String,
        among files: [FileSearchResult],
        limit      : Int = 200
    ) async -> [FileSearchResult] {
        let isPath  = query.contains("/")
        let options : String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var ranked  : [(result: FileSearchResult, rank: Int)] = []
        for file in files {
            guard !Task.isCancelled else { return [] }

            let name = isPath && !file.folder.isEmpty ? file.folder + "/" + file.node.name : file.node.name
            guard let found = name.range(of: query, options: options) else { continue }

            // The whole name, then its beginning, then any other place.
            let isStart = found.lowerBound == name.startIndex
            let isWhole = isStart && (found.upperBound == name.endIndex || name[found.upperBound] == ".")
            ranked.append((file, isWhole ? 0 : isStart ? 1 : 2))
        }
        return ranked
            .sorted { one, other in
                guard one.rank == other.rank else { return one.rank < other.rank }
                guard one.result.node.name.count == other.result.node.name.count else {
                    return one.result.node.name.count < other.result.node.name.count
                }
                return one.result.node.path < other.result.node.path
            }
            .prefix(limit)
            .map(\.result)
    }

    private static func entries(
        of folder   : String,
        in root     : String,
        followsLinks: Bool = true
    ) -> [FileTreeNode]? {
        guard let stream = opendir(folder) else { return nil }
        defer { closedir(stream) }

        var nodes: [FileTreeNode] = []
        while let entry = readdir(stream) {
            let name = withUnsafePointer(to: &entry.pointee.d_name) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) { String(cString: $0) }
            }
            guard name != ".", name != ".." else { continue }

            let path = folder == "/" ? "/" + name : folder + "/" + name
            nodes.append(
                FileTreeNode(
                    path    : path,
                    name    : name,
                    isFolder: isFolder(path, type: Int32(entry.pointee.d_type), in: root, followsLinks: followsLinks),
                    isHidden: name.hasPrefix(".") || noise.contains(name)
                )
            )
        }
        return nodes
    }

    /// A link counts as a folder only when the folder is in the project. One that leads out of it is not to be opened.
    private static func isFolder(
        _ path      : String,
        type        : Int32,
        in root     : String,
        followsLinks: Bool
    ) -> Bool {
        var status = stat()
        switch type {
        case DT_DIR:
            return true
        case DT_LNK:
            guard followsLinks, let place = RealPath.of(path), RealPath.isInside(place, root) else { return false }

            return stat(place, &status) == 0 && status.st_mode & S_IFMT == S_IFDIR
        case DT_UNKNOWN:
            return lstat(path, &status) == 0 && status.st_mode & S_IFMT == S_IFDIR
        default:
            return false
        }
    }
}
