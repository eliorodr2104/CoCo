import Foundation

nonisolated extension GitWorkspaceService {

    /// What the chat's header says of the repository `directoryURL` is in. Lines are counted against the last
    /// commit, staged or not.
    @concurrent
    func summary(at directoryURL: URL) async throws(GitError) -> GitSummary {
        try validateDirectory(directoryURL)

        // File by file, as the changes list them; by folder where there are too many to name.
        var list: Data
        do {
            list = try await output(of: Self.status(untracked: "all"), in: directoryURL)
        } catch .outputLimitExceeded {
            list = try await output(of: Self.status(untracked: "normal"), in: directoryURL)
        }
        let status = GitOutputParser.parseStatus(data: list)
        let lines = status.isUnborn || status.entries.allSatisfy(\.isUntracked)
            ? []
            : GitOutputParser.parseNumstat(
                data: try await output(
                    of: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--numstat", "-z", "HEAD", "--"],
                    in: directoryURL
                )
            )
        return GitSummary(
            branch   : status.branchName ?? status.headCommit.map { String($0.prefix(7)) } ?? "HEAD",
            files    : status.entries.count,
            additions: lines.reduce(0) { $0 + ($1.additions ?? 0) },
            deletions: lines.reduce(0) { $0 + ($1.deletions ?? 0) }
        )
    }

    /// The branch others are compared with, when the repository has one of the usual names.
    @concurrent
    func mainBranch(in workspace: GitWorkspace) async -> String? {
        let names = ["main", "master", "trunk"]
        let known = try? await output(
            of: ["for-each-ref", "--format=%(refname:short)"]
                + names.flatMap { ["refs/heads/\($0)", "refs/remotes/origin/\($0)"] },
            in: workspace.rootURL
        )
        let refs = Set(String(decoding: known ?? Data(), as: UTF8.self).split(separator: "\n").map(String.init))
        return (names + names.map { "origin/\($0)" }).first(where: refs.contains)
    }

    private static func status(untracked: String) -> [String] {
        ["status", "--porcelain=v2", "-z", "--branch", "--untracked-files=\(untracked)"]
    }

    private func output(of arguments: [String], in directoryURL: URL) async throws(GitError) -> Data {
        let output = try await runGit(
            arguments      : arguments,
            in             : directoryURL,
            timeout        : Self.inspectTimeout,
            maxStdoutBytes : Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard output.exitCode == 0 else { throw Self.classifyFailure(exitCode: output.exitCode, stderr: output.stderrText) }

        return output.stdout
    }
}
