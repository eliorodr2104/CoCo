import Foundation

/// File list and rendered patch for a single `GitComparison` (`COCO-014`).
nonisolated struct GitChangeSet: Sendable, Equatable {
    let comparison: GitComparison
    let changes: [GitFileChange]
    let patch: String
    let isTruncated: Bool
    let hasConflicts: Bool
}
