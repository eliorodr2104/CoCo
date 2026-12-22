import Foundation

/// Typed errors emitted by read-only Git workspace inspection (`COCO-014`).
nonisolated enum GitError: Error, Sendable, Equatable, LocalizedError {
    case notRepository
    case commandFailed(exitCode: Int32, detail: String)
    case timedOut
    case cancelled
    case invalidInput(String)
    case outputLimitExceeded
    case unsupportedMutation(String)

    var errorDescription: String? {
        switch self {
        case .notRepository:
            "This folder is not a Git repository."
        case .commandFailed(let exitCode, let detail):
            detail.isEmpty
                ? "Git exited with status \(exitCode)."
                : "Git exited with status \(exitCode): \(detail)"
        case .timedOut:
            "Git command timed out."
        case .cancelled:
            "Git command was cancelled."
        case .invalidInput(let reason):
            "Invalid Git input: \(reason)"
        case .outputLimitExceeded:
            "Git output exceeded the safety size limit."
        case .unsupportedMutation(let operation):
            "Git mutation is disabled in read-only mode: \(operation)"
        }
    }
}
