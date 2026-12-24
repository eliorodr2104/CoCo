import Foundation

nonisolated extension GitWorkspaceService {

    /// A chat waits for it before it opens a box, so a slow disk only costs the drawing.
    private static let historyTimeout: TimeInterval = 1
    private static let historyCommits = 200

    /// The latest commits of the repository `directoryURL` is in: those of its branches, of what they follow and
    /// of its worktrees.
    @concurrent
    func history(at directoryURL: URL) async throws(GitError) -> GitHistory {
        try validateDirectory(directoryURL)

        let worktrees = GitOutputParser.parseWorktrees(data: try await read(["worktree", "list", "--porcelain", "-z"], in: directoryURL))
        let refs      = String(decoding: try await read(["for-each-ref", "--format=%(refname) %(upstream)", "refs/heads", "refs/remotes"], in: directoryURL), as: UTF8.self)
            .split(separator: "\n")
            .map { $0.split(separator: " ") }
        let followed  = refs.compactMap { $0.count > 1 ? String($0[1]) : nil }.prefix(100)
        let revisions = ["HEAD"] + worktrees.prefix(20).compactMap(\.headCommit) + followed + ["--branches"]

        let log = try await read(
            ["log", "--ignore-missing", "--no-show-signature", "--decorate=full", "-z", "-n", "\(Self.historyCommits)", "--format=\(GitHistory.logFormat)"] + revisions + ["--"],
            in: directoryURL
        )
        // With no remote nothing waits to be pushed.
        let hasRemote = refs.contains { $0.first?.hasPrefix("refs/remotes/") == true }
        let unpushed  = hasRemote
            ? try await read(["rev-list", "--ignore-missing", "-n", "\(Self.historyCommits)"] + revisions + ["--not", "--remotes", "--"], in: directoryURL)
            : Data()

        let place = directoryURL.resolvingSymlinksInPath().path + "/"
        let here  = worktrees.filter { place.hasPrefix($0.path.resolvingSymlinksInPath().path + "/") }.max { $0.path.path.count < $1.path.path.count }
        return GitHistory(
            log      : log,
            unpushed : Set(String(decoding: unpushed, as: UTF8.self).split(separator: "\n").map(String.init)),
            worktrees: worktrees.filter { $0 != here && !$0.isBare }
        )
    }

    private func read(_ arguments: [String], in directoryURL: URL) async throws(GitError) -> Data {
        let output = try await runGit(
            arguments      : arguments,
            in             : directoryURL,
            timeout        : Self.historyTimeout,
            maxStdoutBytes : Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard output.exitCode == 0 else { throw Self.classifyFailure(exitCode: output.exitCode, stderr: output.stderrText) }

        return output.stdout
    }
}
