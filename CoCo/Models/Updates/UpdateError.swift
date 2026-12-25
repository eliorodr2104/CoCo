import Foundation

/// Why this copy of the app cannot update itself.
nonisolated enum UpdateError: Error, Equatable, Sendable {

    /// Built without the public key a download is checked with. Nothing is downloaded that cannot be checked.
    case missingKey
    case notStarted(String)

    var message: String {
        switch self {
        case .missingKey:
            "This build has no update key, so it can’t verify a download. New versions are on GitHub."
        case .notStarted(let reason):
            reason
        }
    }
}
