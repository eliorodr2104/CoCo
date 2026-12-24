import Foundation

/// Read-only V1 contract for inspecting Git checkouts, diffs, and worktrees (`COCO-014`).
///
/// Worktree creation and other mutations remain disabled until explicit write authorization
/// is implemented.
nonisolated protocol GitWorkspaceServing: Sendable {
    func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace
    func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet
    func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree]
    /// The branch to compare others with, when there is an obvious one.
    func mainBranch(in workspace: GitWorkspace) async -> String?
}
