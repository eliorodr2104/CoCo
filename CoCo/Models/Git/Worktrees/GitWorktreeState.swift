import Foundation

/// How a worktree was found when it was looked at.
nonisolated enum GitWorktreeState: Sendable, Equatable {

    case found(GitSummary)
    /// Its folder is not there any more, and Git still lists it.
    case missing
    case unreadable
}
