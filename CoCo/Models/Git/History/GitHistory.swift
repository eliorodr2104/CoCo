import Foundation

/// A repository's latest commits as they are now, with the branches, tags and worktrees that stand on them.
nonisolated struct GitHistory: Sendable, Hashable {

    struct Ref: Sendable, Hashable {
        enum Kind: Sendable, Hashable { case branch, remote, tag, worktree }

        let kind: Kind
        let name: String
        /// The folder of the other worktree it is checked out in.
        var worktree: String?
    }

    struct Commit: Sendable, Hashable {
        let hash   : String
        let parents: [String]
        let subject: String
        var refs   : [Ref] = []
        var author : String = ""
        var date   : Date?
        /// Where the worktree that was looked at stands.
        var isHead     = false
        /// Whether no remote has it. Never so in a repository that has none.
        var isUnpushed = false
    }

    /// The most commits a drawing has.
    static let shown = 12

    /// No commit comes before one that was made from it.
    let commits: [Commit]

    init(_ commits: [Commit]) {
        self.commits = Self.sorted(commits)
    }

    /// The latest commits, or those that led to where the worktree stands when the latest are all elsewhere.
    var graph: GitGraph? {
        guard !commits.isEmpty else { return nil }

        let latest = commits.prefix(Self.shown)
        if latest.contains(where: \.isHead) || !commits.contains(where: \.isHead) { return GitGraph(Array(latest)) }

        var reached = Set(commits.filter(\.isHead).map(\.hash))
        let line    = commits.filter { commit in
            guard reached.contains(commit.hash) else { return false }

            reached.formUnion(commit.parents)
            return true
        }
        return GitGraph(Array(line.prefix(Self.shown)))
    }

    /// Only these commits, by the start of their hashes, or nil when one is not known.
    func graph(of hashes: [String]) -> GitGraph? {
        let found = hashes.compactMap { hash in commits.first { $0.hash.hasPrefix(hash) } }
        guard found.count == hashes.count, !found.isEmpty else { return nil }

        // A log can leave commits out, or go the other way: only those next in it are joined.
        return GitGraph(found.enumerated().map { index, commit in
            let below = Set(found[(index + 1)...].map(\.hash))
            return Commit(
                hash: commit.hash, parents: commit.parents.filter(below.contains), subject: commit.subject,
                refs: commit.refs, author: commit.author, date: commit.date, isHead: commit.isHead, isUnpushed: commit.isUnpushed
            )
        })
    }

    /// Git sorts by date, and commits made within a second, as a rebase does, can come before what came of them.
    private static func sorted(_ commits: [Commit]) -> [Commit] {
        let known    = Set(commits.map(\.hash))
        var children = [String: Int]()
        for parent in commits.flatMap({ Set($0.parents) }) where known.contains(parent) { children[parent, default: 0] += 1 }

        var rest   = commits
        var sorted : [Commit] = []
        while let next = rest.firstIndex(where: { children[$0.hash, default: 0] == 0 }) {
            let commit = rest.remove(at: next)
            Set(commit.parents).forEach { children[$0]? -= 1 }
            sorted.append(commit)
        }
        return sorted
    }
}
