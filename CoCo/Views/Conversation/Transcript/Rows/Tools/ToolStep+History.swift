import Foundation

nonisolated extension ToolStep {

    /// Which commits a Git step is best drawn with.
    enum History: Sendable, Hashable {
        /// Those of the repository as it is now.
        case latest
        /// Those it printed, by their hashes.
        case listed([String])
    }

    /// The Git commands that add commits, or move a branch, a tag or a worktree.
    private static let movers: Set = [
        "am", "branch", "checkout", "cherry-pick", "commit", "fetch", "merge", "pull", "push", "rebase", "reset", "revert", "switch", "tag", "worktree",
    ]

    /// The steps of `steps` that are drawn with commits: each log, and of what moved them only the last, as they
    /// would all show the same.
    static func histories(in steps: [ToolStep]) -> [(index: Int, history: History)] {
        let done  = steps.indices.filter { steps[$0].isGit && steps[$0].state == .completed }
        let moved = done.last { index in
            // After `--` come files, as in `git checkout -- a.swift`.
            steps[index].command.gitCalls.contains { movers.contains($0[0]) && !$0.contains("--") }
        }
        return done.compactMap { index in
            if index == moved { return (index, .latest) }
            guard case .log(let commits) = steps[index].report else { return nil }

            return (index, .listed(commits.prefix(GitReport.shownLines).map(\.hash)))
        }
    }
}
