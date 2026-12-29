#if os(macOS)
import AppKit

nonisolated extension RowPreparation {

    /// The most files or commits listed; Copy has them all.
    private static let gitLines = GitReport.shownLines
    private static let barLength = 5
    static let unpushedKey       = "Not pushed yet"
    /// The most names beside a commit.
    private static let gitRefs   = 3

    /// A Git command's result as words, counts and small bars, all of it text: it is measured off the main
    /// thread and selected like any other. What it is about heads it, and what it comes to closes it.
    ///
    /// `graph` is what the commits it is about look like in their history.
    static func gitBlocks(_ report: GitReport, graph: GitGraph?, index: Int) -> [PreparedBlock] {
        var header = PreparedBlock(kind: .toolHeader(index: index))
        var body   = PreparedBlock(kind: .git(index: index))
        var footer = PreparedBlock(kind: .toolFooter(index: index))
        var drawn  = graph.map { graphBlock($0, index: index) }
        func title(_ words: String, _ facts: String) {
            header.append(words, role: .toolTitle)
            header.append("   \(facts)", role: .toolPlace)
        }
        func sum(_ changes: GitReport.Changes) {
            append(changes, to: &body)
            if let summary = changes.summary ?? total(of: changes.files) { appendSummary(summary, to: &footer) }
        }
        switch report {
        case .status(let status):
            if status.branch == nil { header.append("Status", role: .toolTitle) }
            appendBranch(of: status, to: &header)
            append(status, to: &body)
        case .changes(let changes):
            title("Changes", changes.files.count == 1 ? "1 file" : "\(changes.files.count) files")
            sum(changes)
        case .log(let commits):
            title("History", commits.count == 1 ? "1 commit" : "\(commits.count) commits")
            if let graph { drawn = graphBlock(graph, listed: commits, index: index) } else { append(commits, to: &body) }
        case .committed(let commit, let branch, let changes, let pushed):
            header.append(pushed == nil ? "Committed to  " : "Committed and pushed to  ", role: .toolCaption)
            appendBranch(branch, to: &header)
            if let graph, graph.rows.contains(where: { $0.commit.hash.hasPrefix(commit.hash) }) {
                drawn = graphBlock(graph, made: commit, index: index)
            } else {
                append(commit, to: &body)
            }
            if let pushed { append(pushed, to: &body) }
            if let changes { appendSummary(changes, to: &footer) }
        case .worktrees(let worktrees):
            title("Worktrees", "\(worktrees.count)")
            for worktree in worktrees.prefix(gitLines) {
                newLine(&body)
                if let branch = worktree.branch { appendBranch(branch, to: &body) }
                if let hash = worktree.hash { body.append("\(hash)  ", role: .toolSyntax(.type)) }
                let path = worktree.path as NSString
                body.append(path.lastPathComponent, role: .toolTarget)
                body.append("   in \((path.deletingLastPathComponent as NSString).abbreviatingWithTildeInPath)", role: .toolPlace)
            }
            appendRest(of: worktrees.count, to: &body)
        case .branches(let branches):
            title("Branches", "\(branches.count)")
            append(branches, to: &body)
        case .switched(let branch, let isNew):
            header.append(isNew ? "New branch  " : "Now on  ", role: .toolCaption)
            appendBranch(branch, to: &header)
        case .transfer(let transfer):
            header.append(transfer.isUpToDate ? "Already up to date" : transfer.remote ?? "Remote", role: .toolTitle)
            append(transfer, to: &body)
            if let changes = transfer.changes { sum(changes) }
        }
        return [header, body, drawn, footer].compactMap(\.self).filter { $0.length > 0 }
    }

    // MARK: History

    /// A line for each commit, beside which its dot is drawn. What the command made, or else where the worktree
    /// stands, is written stronger; `listed` has what a log printed of each.
    static func graphBlock(
        _ graph: GitGraph,
        listed : [GitReport.Commit] = [],
        made   : GitReport.Commit? = nil,
        index  : Int
    ) -> PreparedBlock {
        var block = PreparedBlock(kind: .git(index: index), graph: graph)
        for (row, commit) in graph.rows.map(\.commit).enumerated() {
            newLine(&block)
            block.append(String(commit.hash.prefix(7)), role: .toolSyntax(.type))
            block.append("  ", role: .toolPlace)
            for ref in commit.refs.prefix(gitRefs) {
                if ref.kind != .worktree { appendBranch(ref.name, to: &block) }
                if let folder = ref.kind == .worktree ? ref.name : ref.worktree { block.append("in worktree \(folder)   ", role: .toolPlace) }
            }
            if commit.refs.count > gitRefs { block.append("+\(commit.refs.count - gitRefs)   ", role: .toolPlace) }
            let isStrong = !listed.isEmpty || (made.map { commit.hash.hasPrefix($0.hash) } ?? commit.isHead)
            block.append(commit.subject, role: isStrong ? .toolTitle : .toolCaption)
            if listed.indices.contains(row) {
                let facts = [listed[row].author, listed[row].date].compactMap(\.self).joined(separator: " · ")
                if !facts.isEmpty { block.append("   \(facts)", role: .toolPlace) }
            }
        }
        if graph.hasUnpushed {
            newLine(&block)
            block.append(unpushedKey, role: .toolPlace)
        }
        appendRest(of: listed.count, to: &block)
        return block
    }

    // MARK: Status

    private static func appendBranch(of status: GitReport.Status, to block: inout PreparedBlock) {
        if let branch = status.branch {
            appendBranch(branch, to: &block)
            if let upstream = status.upstream {
                let distance = [status.ahead > 0 ? "\(status.ahead) ahead" : nil, status.behind > 0 ? "\(status.behind) behind" : nil]
                    .compactMap(\.self).joined(separator: ", ")
                block.append(distance.isEmpty ? "up to date with \(upstream)" : "\(distance) of \(upstream)", role: .toolPlace)
            }
        }
    }

    private static func append(_ status: GitReport.Status, to block: inout PreparedBlock) {
        if status.isClean {
            newLine(&block)
            block.append("Nothing to commit", role: .toolCaption)
        }
        for (title, files, role) in [
            ("In conflict", status.conflicted, .gitRemoved),
            ("Staged", status.staged, .gitAdded),
            ("Changed", status.changed, .toolSyntax(.number)),
            ("Untracked", status.untracked, .toolArguments),
        ] as [(String, [GitReport.File], PreparedText.Role)] where !files.isEmpty {
            newLine(&block)
            block.append(title, role: .toolTitle)
            block.append("  \(files.count)", role: .toolPlace)
            for file in files.prefix(gitLines) {
                newLine(&block)
                block.append("\(file.code)   ", role: role)
                block.append(file.path, role: .toolTarget)
            }
            appendRest(of: files.count, to: &block)
        }
    }

    // MARK: Changes

    private static func append(_ changes: GitReport.Changes, to block: inout PreparedBlock) {
        for change in changes.files.prefix(gitLines) {
            newLine(&block)
            append(change, to: &block)
        }
        appendRest(of: changes.files.count, to: &block)
    }

    /// `+12 −3 ■■■■□ path`, in columns.
    private static func append(_ change: GitReport.Change, to block: inout PreparedBlock) {
        guard let total = change.total else {
            block.append("\t\tbinary\t", role: .toolPlace)
            block.append("\t\(change.path)", role: .toolTarget)
            return
        }
        if change.additions == nil, change.deletions == nil {
            block.append("\t\t\(total)", role: .toolArguments)
        } else {
            block.append("\t" + (change.additions.map { $0 > 0 ? "+\($0)" : "" } ?? ""), role: .gitAdded)
            block.append("\t" + (change.deletions.map { $0 > 0 ? "−\($0)" : "" } ?? ""), role: .gitRemoved)
        }
        // At least one square for each side that changed.
        let green = total == 0 ? 0 : min(barLength - (change.share < 1 ? 1 : 0), max(change.share > 0 ? 1 : 0, Int((change.share * Double(barLength)).rounded())))
        block.append("\t", role: .toolPlace)
        block.append(String(repeating: "■", count: green), role: .gitAdded)
        block.append(String(repeating: "■", count: total == 0 ? 0 : barLength - green), role: .gitRemoved)
        block.append("\t", role: .toolPlace)
        block.append(change.path, role: .toolTarget)
    }

    /// Only when every file's lines were counted.
    private static func total(of files: [GitReport.Change]) -> String? {
        let added   = files.compactMap(\.additions)
        let removed = files.compactMap(\.deletions)
        guard files.count > 1, added.count == files.count, removed.count == files.count else { return nil }

        return "\(files.count) files changed, \(added.reduce(0, +)) insertions(+), \(removed.reduce(0, +)) deletions(-)"
    }

    /// Git's own summary, its counts in their colours.
    private static func appendSummary(_ summary: String, to block: inout PreparedBlock) {
        for (index, part) in summary.components(separatedBy: ", ").enumerated() {
            if index > 0 { block.append("    ", role: .toolPlace) }
            let count = part.prefix(while: \.isNumber)
            if part.contains("(+)") {
                block.append("+\(count)", role: .gitAdded)
            } else if part.contains("(-)") {
                block.append("−\(count)", role: .gitRemoved)
            } else {
                block.append(part, role: .toolPlace)
            }
        }
    }

    // MARK: Commits and branches

    private static func append(_ commits: [GitReport.Commit], to block: inout PreparedBlock) {
        for commit in commits.prefix(gitLines) {
            newLine(&block)
            append(commit, to: &block)
        }
        appendRest(of: commits.count, to: &block)
    }

    private static func append(_ commit: GitReport.Commit, to block: inout PreparedBlock) {
        block.append(commit.hash, role: .toolSyntax(.type))
        block.append("  ", role: .toolPlace)
        if let refs = commit.refs { appendBranch(refs.replacingOccurrences(of: "HEAD -> ", with: ""), to: &block) }
        block.append(commit.subject, role: .toolTitle)
        let facts = [commit.author, commit.date].compactMap(\.self).joined(separator: " · ")
        if !facts.isEmpty { block.append("   \(facts)", role: .toolPlace) }
    }

    private static func append(_ branches: [GitReport.Branch], to block: inout PreparedBlock) {
        for branch in branches.prefix(gitLines) {
            newLine(&block)
            if branch.isCurrent {
                appendBranch(branch.name, to: &block)
                block.append("current", role: .toolPlace)
            } else {
                block.append("\u{202F}\(branch.name)", role: .toolArguments)
            }
        }
        appendRest(of: branches.count, to: &block)
    }

    private static func append(_ transfer: GitReport.Transfer, to block: inout PreparedBlock) {
        for update in transfer.updates {
            newLine(&block)
            appendBranch(update.from, to: &block)
            block.append("→  ", role: .toolPlace)
            appendBranch(update.to, to: &block)
            block.append(update.range, role: .toolSyntax(.type))
        }
    }

    // MARK: Pieces

    /// A name on a ground of its own, with a little room either side.
    private static func appendBranch(_ name: String, to block: inout PreparedBlock) {
        block.append("\u{202F}", role: .toolPlace)
        block.append(name, role: .gitBranch)
        block.append("\u{202F}  ", role: .toolPlace)
    }

    private static func newLine(_ block: inout PreparedBlock) {
        if block.length > 0 { block.append("\n", role: .toolPlace) }
    }

    private static func appendRest(of count: Int, to block: inout PreparedBlock) {
        guard count > gitLines else { return }

        newLine(&block)
        block.append("… \(count - gitLines) more", role: .toolPlace)
    }
}
#endif
