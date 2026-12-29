import Foundation

/// A file of a project, by where it really is.
nonisolated struct ProjectFile: Sendable, Hashable, Identifiable {

    /// The project's folder, with every link in it followed.
    let root: String
    /// The file itself, with every link in it followed. Always under `root`.
    let path: String

    var id: String { path }
    var url: URL { URL(filePath: path, directoryHint: .notDirectory) }
    var name: String { (path as NSString).lastPathComponent }
    var folder: String { (path as NSString).deletingLastPathComponent }

    /// From the project's folder, as in `Sources/App.swift`.
    var relativePath: String {
        String(path.dropFirst(root == "/" ? 1 : root.count + 1))
    }
}
