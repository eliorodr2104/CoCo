import Foundation

nonisolated extension GitHistory {

    /// What `git log` is asked for each commit, a line of fields that no subject can break.
    static let logFormat = "%H%x1f%P%x1f%D%x1f%an%x1f%at%x1f%s"

    /// Reads a log written as `logFormat` with full names and NUL between commits.
    init(
        log      : Data,
        unpushed : Set<String>,
        worktrees: [GitWorktree]
    ) {
        self.init(String(decoding: log, as: UTF8.self).split(separator: "\0").compactMap { line in
            let fields = line.split(separator: "\u{1F}", maxSplits: 5, omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 6 else { return nil }

            let hash   = fields[0]
            let here   = worktrees.filter { $0.headCommit == hash }
            var commit = Commit(hash: hash, parents: fields[1].split(separator: " ").map(String.init), subject: fields[5], author: fields[3])
            commit.date       = TimeInterval(fields[4]).map(Date.init(timeIntervalSince1970:))
            commit.isUnpushed = unpushed.contains(hash)
            for name in fields[2].components(separatedBy: ", ") where !name.isEmpty {
                if name == "HEAD" || name.hasPrefix("HEAD -> ") { commit.isHead = true }
                guard var ref = Self.ref(name) else { continue }

                if ref.kind == .branch { ref.worktree = here.first { $0.branchName == ref.name }?.path.lastPathComponent }
                commit.refs.append(ref)
            }
            commit.refs += here.filter { $0.branchName == nil }.map { Ref(kind: .worktree, name: $0.path.lastPathComponent) }
            return commit
        })
    }

    private static func ref(_ decoration: String) -> Ref? {
        let name = decoration.replacing(/^(?:HEAD -> |tag: )/, with: "")
        for (prefix, kind) in [("refs/heads/", .branch), ("refs/remotes/", .remote), ("refs/tags/", .tag)] as [(String, Ref.Kind)]
        where name.hasPrefix(prefix) && !name.hasSuffix("/HEAD") {
            return Ref(kind: kind, name: String(name.dropFirst(prefix.count)))
        }
        return nil
    }
}
