import Foundation

/// What CoCo asks Git for: checkouts, diffs, commits and worktrees (`COCO-014`).
///
/// It only reads, but for the two that add and remove a worktree. Those run when the person asks for them and at no
/// other time, and neither can take away work that is not committed.
nonisolated protocol GitWorkspaceServing: Sendable {
    func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace
    func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet
    func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree]
    /// The branch to compare others with, when there is an obvious one.
    func mainBranch(in workspace: GitWorkspace) async -> String?
    /// The latest commits, with the branches and worktrees that stand on them.
    func history(at directoryURL: URL) async throws(GitError) -> GitHistory
    /// Where a checkout stands and how much in it is not committed.
    func summary(at directoryURL: URL) async throws(GitError) -> GitSummary
    func add(_ worktree: GitNewWorktree, to workspace: GitWorkspace) async throws(GitError)
    /// Refuses one with work that is not committed.
    func remove(_ worktree: GitWorktree, from workspace: GitWorkspace) async throws(GitError)
}
