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

    /// Where there is little room, a branch by its name alone, whatever remote it is on.
    var shortTitle: String {
        guard case .branch(let base) = self else { return displayTitle }

        return (base as NSString).lastPathComponent
    }

    var help: String {
        switch self {
        case .uncommitted:      "Everything not committed in this checkout, whoever changed it"
        case .staged:           "What the next commit would have"
        case .branch(let base): "All that is different from \(base)"
        }
    }
}
