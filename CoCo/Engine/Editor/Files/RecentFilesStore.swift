import Foundation

/// The files that were opened last in each project, the newest first, kept from one launch to the next.
actor RecentFilesStore {

    static let limit = 8

    private var file: PreservedJSONFile

    /// From each project's folder, by where that really is. Read the first time it is asked for.
    private lazy var paths: [String: [String]] = file.read([String: [String]].self) ?? [:]

    /// Without a file they are only known until the app quits.
    init(fileURL: URL?) {
        file = PreservedJSONFile(url: fileURL)
    }

    /// Those that are still there. The others are forgotten.
    func files(in folder: URL) -> [ProjectFile] {
        // A project that can not be reached now may be there again later, with its files.
        guard let root = RealPath.of(folder.path(percentEncoded: false)) else { return [] }

        let known = paths[root] ?? []
        let found = known
            .map { ProjectFile(root: root, path: root == "/" ? "/\($0)" : "\(root)/\($0)") }
            .filter { file in RealPath.of(file.path).map { RealPath.isInside($0, root) } == true }
        if found.count != known.count { keep(found.map(\.relativePath), of: root) }
        return found
    }

    func note(_ file: ProjectFile) {
        let others = (paths[file.root] ?? []).filter { $0 != file.relativePath }
        keep(Array(([file.relativePath] + others).prefix(Self.limit)), of: file.root)
    }

    private func keep(_ files: [String], of root: String) {
        guard paths[root] != files else { return }

        paths[root] = files
        // Nothing is lost with it that a person made.
        try? file.write(paths)
    }
}
