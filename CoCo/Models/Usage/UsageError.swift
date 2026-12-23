import Foundation

/// Why the usage history could not be read, kept, or handed over.
nonisolated enum UsageError: LocalizedError {

    case stopped
    case failed(any Error)

    var errorDescription: String? {
        switch self {
            case .stopped:           "Stopped"
            case .failed(let error): error.localizedDescription
        }
    }
}
