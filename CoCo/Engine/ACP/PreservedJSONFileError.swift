import Foundation

/// Why a `PreservedJSONFile` was not written.
nonisolated enum PreservedJSONFileError: LocalizedError {

    /// What is there could not be read nor moved away, and is not written over.
    case unreadable(URL)
    case failed(any Error)

    var errorDescription: String? {
        switch self {
            case .unreadable(let url):
                "“\(url.lastPathComponent)” could not be read, and a backup could not be made. "
                    + "Nothing is saved over it: move the file at \(url.path) elsewhere to save again."
            case .failed(let error):
                error.localizedDescription
        }
    }
}
