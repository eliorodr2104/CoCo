import Foundation

/// What a Git command an agent ran printed, understood well enough to be shown rather than read.
///
/// Reading is strict: a line that is not known makes it no report at all, and the output is shown as it is. No
/// number here is a guess: a `--stat` graph drawn to scale gives a file's total, not how it splits.
nonisolated enum GitReport: Sendable, Hashable {

    case status(Status)
    case changes(Changes)
    case log([Commit])
    /// `pushed` is what a push in the same command did.
    case committed(Commit, branch: String, changes: String?, pushed: Transfer? = nil)
    case branches([Branch])
    case switched(to: String, isNew: Bool)
    case transfer(Transfer)
    case worktrees([Worktree])

    /// The most files or commits listed.
    static let shownLines = 14

    struct File: Sendable, Hashable {
        /// Git's letter for what happened to it, as `M`.
        let code: String
        let path: String
    }

    struct Status: Sendable, Hashable {
        var branch    : String?
        var upstream  : String?
        var ahead     = 0
        var behind    = 0
        var conflicted: [File] = []
        var staged    : [File] = []
        var changed   : [File] = []
        var untracked : [File] = []

        var isClean: Bool { conflicted.isEmpty && staged.isEmpty && changed.isEmpty && untracked.isEmpty }
    }

    struct Change: Sendable, Hashable {
        let path     : String
        /// Lines added and removed, when Git said how many of each.
        let additions: Int?
        let deletions: Int?
        /// All of them; nil for a binary file.
        let total    : Int?
        /// How much of the change is additions, from 0 to 1.
        let share    : Double
    }

    struct Changes: Sendable, Hashable {
        var files  : [Change]
        /// Git's own last line, as `3 files changed, 10 insertions(+)`.
        var summary: String?
    }

    struct Commit: Sendable, Hashable {
        let hash   : String
        var subject: String
        var refs   : String?
        var author : String?
        var date   : String?
    }

    struct Branch: Sendable, Hashable {
        let name     : String
        let isCurrent: Bool
    }

    struct Worktree: Sendable, Hashable {
        let path  : String
        let hash  : String?
        let branch: String?
    }

    struct Transfer: Sendable, Hashable {
        struct Update: Sendable, Hashable {
            /// The commits it moved over, as `1a6fbfd..3bf9642`, or what Git says instead, as `new branch`.
            let range: String
            let from : String
            let to   : String
        }

        var remote    : String?
        var updates   : [Update] = []
        var changes   : Changes?
        var isUpToDate = false
    }

    /// The report in a few words, for the line of a tool that is closed.
    var summary: String {
        switch self {
        case .status(let status):
            let counts = [
                (status.conflicted.count, "in conflict"), (status.staged.count, "staged"),
                (status.changed.count, "changed"), (status.untracked.count, "untracked"),
            ]
            let files = counts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
            return [status.branch, status.isClean ? "clean" : files].compactMap(\.self).joined(separator: " · ")
        case .changes(let changes):
            let count = changes.files.count
            return changes.summary.map(Self.brief) ?? "\(count) \(count == 1 ? "file" : "files")"
        case .log(let commits):
            return "\(commits.count) \(commits.count == 1 ? "commit" : "commits")"
        case .committed(let commit, let branch, _, let pushed):
            return "\(branch) · \(commit.hash)" + (pushed == nil ? "" : " · pushed")
        case .worktrees(let worktrees):
            return "\(worktrees.count) \(worktrees.count == 1 ? "worktree" : "worktrees")"
        case .branches(let branches):
            return branches.first(where: \.isCurrent)?.name ?? "\(branches.count) branches"
        case .switched(let branch, let isNew):
            return isNew ? "new branch \(branch)" : branch
        case .transfer(let transfer):
            return transfer.isUpToDate ? "up to date" : transfer.updates.first.map { "\($0.from) → \($0.to)" } ?? transfer.changes?.summary.map(Self.brief) ?? ""
        }
    }

    /// `3 files changed, 66 insertions(+), 27 deletions(-)` as `3 files  +66  −27`.
    private static func brief(_ summary: String) -> String {
        summary.components(separatedBy: ", ").map { part in
            let count = part.prefix(while: \.isNumber)
            return part.contains("(+)") ? "+\(count)" : part.contains("(-)") ? "−\(count)" : part.replacingOccurrences(of: " changed", with: "")
        }
        .joined(separator: "  ")
    }
}
