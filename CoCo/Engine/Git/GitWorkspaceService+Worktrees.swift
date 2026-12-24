import Foundation

/// The only two things here that write. Neither is ever forced: Git itself refuses to write over a folder or a
/// branch, and to remove a worktree with files that are changed, new or locked.
nonisolated extension GitWorkspaceService {

    /// All of a project is written to disk.
    private static let checkoutTimeout: TimeInterval = 180

    @concurrent
    func add(_ worktree: GitNewWorktree, to workspace: GitWorkspace) async throws(GitError) {
        try validateDirectory(workspace.rootURL)
        let branch = worktree.branch
        guard try await run(["check-ref-format", "--branch", branch], in: workspace, timeout: Self.inspectTimeout).exitCode == 0 else {
            throw .invalidInput("“\(branch)” is not a name Git takes for a branch.")
        }

        let path   = worktree.folder.standardizedFileURL.path(percentEncoded: false)
        let parent = worktree.folder.deletingLastPathComponent()
        guard !FileManager.default.fileExists(atPath: path) else {
            throw .invalidInput("There is something at \(path) already.")
        }
        try validateDirectory(parent)
        guard FileManager.default.isWritableFile(atPath: parent.path(percentEncoded: false)) else {
            throw .invalidInput("CoCo may not write in \(parent.path(percentEncoded: false)).")
        }

        // By its commit, so that a branch of a remote is started from and not followed.
        let base   = try await commit(named: Self.validateRevision(worktree.base), in: workspace)
        let output = try await run(["worktree", "add", "-b", branch, "--", path, base], in: workspace, timeout: Self.checkoutTimeout)
        guard output.exitCode == 0 else { throw Self.classifyFailure(exitCode: output.exitCode, stderr: output.stderrText) }
    }

    @concurrent
    func remove(_ worktree: GitWorktree, from workspace: GitWorkspace) async throws(GitError) {
        try validateDirectory(workspace.rootURL)
        guard !worktree.isPrimary, !worktree.isBare else {
            throw .invalidInput("This is the repository itself, and not one of its worktrees.")
        }
        guard worktree.path.standardizedFileURL.path != workspace.rootURL.standardizedFileURL.path else {
            throw .invalidInput("This is the worktree the chat is in.")
        }

        // With no slash at its end, which Git does not take for a folder that is gone.
        let path   = worktree.path.path
        let output = try await run(["worktree", "remove", "--", path], in: workspace, timeout: Self.checkoutTimeout)
        guard output.exitCode == 0 else { throw Self.classifyFailure(exitCode: output.exitCode, stderr: output.stderrText) }
    }

    private func run(_ arguments: [String], in workspace: GitWorkspace, timeout: TimeInterval) async throws(GitError) -> ProcessOutput {
        try await runGit(
            arguments      : arguments,
            in             : workspace.rootURL,
            timeout        : timeout,
            maxStdoutBytes : Self.maxMetadataBytes,
            truncateOnLimit: false
        )
    }
}
