import Foundation

/// The parts of `Details`, side by side in its picker.
nonisolated enum GitSection: Sendable, Hashable, CaseIterable {

    /// In one of its comparisons, which are chosen under it.
    case changes
    case commits
    case worktrees

    var title: String {
        switch self {
        case .changes:   "Changes"
        case .commits:   "Commits"
        case .worktrees: "Worktrees"
        }
    }

    var help: String {
        switch self {
        case .changes:   "What is different in this checkout"
        case .commits:   "The latest commits, and the branches they are on"
        case .worktrees: "The folders this repository is checked out in"
        }
    }
}
