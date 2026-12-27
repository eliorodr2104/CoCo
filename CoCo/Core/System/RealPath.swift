import Foundation

/// Where paths really lead, as the system follows them.
nonisolated enum RealPath {

    /// `path` with every link and `..` in it followed. Nil when nothing is there.
    static func of(_ path: String) -> String? {
        // C would read only what comes before a NUL.
        guard !path.isEmpty, !path.contains("\0"), let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }

        return String(cString: resolved)
    }

    /// Whether `path` is under `root`, or is it. Both are to be real already.
    static func isInside(_ path: String, _ root: String) -> Bool {
        path == root || path.hasPrefix(root == "/" ? root : root + "/")
    }
}
