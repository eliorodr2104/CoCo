import Foundation

/// Read-only description of a Git worktree attached to a repository (`COCO-014`).
nonisolated struct GitWorktree: Sendable, Equatable, Identifiable {
    let path: URL
    let branchName: String?
    let headCommit: String?
    let isLocked: Bool
    let isBare: Bool
    let isPrimary: Bool

    var id: String {
        path.path(percentEncoded: false)
    }
}
