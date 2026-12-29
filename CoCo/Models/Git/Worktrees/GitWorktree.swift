import Foundation

/// A Git worktree attached to a repository, as Git lists it (`COCO-014`).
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
