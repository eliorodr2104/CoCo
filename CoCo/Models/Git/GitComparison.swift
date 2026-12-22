import Foundation

/// Selects which diff comparison to display in the Git inspector (`COCO-014`).
nonisolated enum GitComparison: Sendable, Equatable, Hashable {
    case workingTree
    case staged
    case branch(base: String)

    var displayTitle: String {
        switch self {
        case .workingTree:
            "Working Tree"
        case .staged:
            "Staged"
        case .branch(let base):
            base.isEmpty ? "Branch" : "Branch (\(base))"
        }
    }
}
