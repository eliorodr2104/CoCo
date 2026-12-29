import Foundation

/// File list and rendered patch for a single `GitComparison` (`COCO-014`).
nonisolated struct GitChangeSet: Sendable, Equatable {

    /// How the files Git does not know yet are among the changes.
    nonisolated enum Untracked: Sendable, Equatable {
        /// Each of them is there, or the comparison has none by nature, as what is staged.
        case listed
        /// There are too many: a folder stands for all that is in it.
        case byFolder
        case omitted
    }

    let comparison: GitComparison
    let changes: [GitFileChange]
    let patch: String
    let isTruncated: Bool
    let hasConflicts: Bool
    var untracked: Untracked = .listed
}
