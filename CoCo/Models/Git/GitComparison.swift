import Foundation

/// Selects which diff comparison to display in the Git inspector (`COCO-014`).
nonisolated enum GitComparison: Sendable, Equatable, Hashable {
    /// The files as they are now, staged or not, against the last commit.
    case uncommitted
    case staged
    /// The files as they are now against another branch.
    case branch(base: String)

    var displayTitle: String {
        switch self {
        case .uncommitted:
            "Uncommitted"
        case .staged:
            "Staged"
        case .branch(let base):
            "Against \(base)"
        }
    }

    /// Where there is little room, the branch by its name alone.
    var shortTitle: String {
        if case .branch(let base) = self { base } else { displayTitle }
    }
}
