#if os(macOS)
import Foundation

/// Why something asked of the file tree was not done.
nonisolated enum FileTreeActionError: Error, Sendable, Equatable, LocalizedError {
    case badName
    case exists(String)
    case unsaved(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .badName:            "A name cannot be empty, “.” or “..”, or have a “/” in it."
        case .exists(let name):   "There is something named “\(name)” there already."
        case .unsaved(let name):  "“\(name)” has changes that could not be saved. Save it first."
        case .failed(let reason): reason
        }
    }
}
#endif
