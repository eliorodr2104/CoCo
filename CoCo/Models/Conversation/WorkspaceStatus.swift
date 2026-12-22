import Foundation

/// Evaluates whether an approved project folder URL still resolves to a directory on disk (`COCO-012`).
///
/// Callers must never fall back to the user's home directory when status is `.missing` or `.notDirectory`.
nonisolated enum WorkspaceStatus: Sendable, Equatable {

    case available(URL)
    case missing(URL)
    case notDirectory(URL)

    var url: URL {
        switch self {
        case .available(let url), .missing(let url), .notDirectory(let url):
            url
        }
    }

    var isAvailable: Bool {
        if case .available = self { true } else { false }
    }

    /// Human-readable explanation suitable for surfacing before session creation.
    var message: String {
        switch self {
        case .available(let url):
            "Folder is available (\(url.lastPathComponent))."
        case .missing(let url):
            "The selected project folder could not be found (\(url.lastPathComponent)). It may have been moved or deleted. Locate the folder before sending."
        case .notDirectory(let url):
            "The selected project path is not a folder (\(url.lastPathComponent)). Choose a valid folder before sending."
        }
    }

    /// Checks `url` without falling back to any other directory. Returns `nil` when `url` is `nil`.
    static func evaluate(
        _ url      : URL?,
        fileManager: FileManager = .default
    ) -> WorkspaceStatus? {
        guard let url else { return nil }

        let normalized = url.standardizedFileURL
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: normalized.path, isDirectory: &isDirectory) else {
            return .missing(normalized)
        }
        guard isDirectory.boolValue else {
            return .notDirectory(normalized)
        }
        return .available(normalized)
    }
}
