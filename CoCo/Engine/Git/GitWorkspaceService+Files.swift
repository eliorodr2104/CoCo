import Foundation

/// What the file tree's menu writes, each only when the person asks. Paths are taken as they are written, never as
/// patterns. The filters of the person's and the repository's configuration run, as they do for `git add` anywhere.
nonisolated extension GitWorkspaceService {

    @concurrent
    func stage(_ paths: [String], in workspace: GitWorkspace) async throws(GitError) {
        try await write(["add", "-A"], paths, in: workspace)
    }

    @concurrent
    func unstage(_ paths: [String], in workspace: GitWorkspace) async throws(GitError) {
        // Before a first commit there is nothing to restore from: the files are taken out of the index.
        try await write(workspace.isUnborn ? ["rm", "--cached", "-r", "-f", "-q"] : ["restore", "--staged"], paths, in: workspace)
    }

    /// Takes the files back to what is staged, or committed. What is staged is kept, and new files are left alone.
    @concurrent
    func discard(_ paths: [String], in workspace: GitWorkspace) async throws(GitError) {
        try await write(["restore", "--worktree"], paths, in: workspace)
    }

    private func write(_ command: [String], _ paths: [String], in workspace: GitWorkspace) async throws(GitError) {
        try validateDirectory(workspace.rootURL)
        let output = try await runGit(
            arguments      : ["--literal-pathspecs"] + command + ["--"] + paths,
            in             : workspace.rootURL,
            timeout        : Self.diffTimeout,
            maxStdoutBytes : Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard output.exitCode == 0 else { throw Self.classifyFailure(exitCode: output.exitCode, stderr: output.stderrText) }
    }
}
