import Foundation

nonisolated extension GitReport {

    /// Reads what `command` printed: the last of its Git calls that `output` fits, or nil.
    init?(
        command: ShellCommand,
        output : String
    ) {
        let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard !lines.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return nil }

        let calls = command.gitCalls
        for call in calls.reversed() {
            if let report = Self.report(of: call, lines) {
                self = report
                return
            }
        }
        guard calls.contains(where: { $0[0] == "commit" }), calls.contains(where: { $0[0] == "push" }),
              let report = Self.published(lines) else { return nil }

        self = report
    }

    /// What a commit and the push after it printed, one after the other; which of the two streams comes first
    /// depends on the agent.
    private static func published(_ lines: [String]) -> GitReport? {
        guard let line = lines.firstIndex(where: { $0.hasPrefix("[") }), lines.count < 200 else { return nil }

        for cut in lines.indices.dropFirst() {
            let (commit, push) = line < cut ? (lines[..<cut], lines[cut...]) : (lines[cut...], lines[..<cut])
            if let transfer = transfer(Array(push)), case .committed(let made, let branch, let changes, _)? = committed(Array(commit)) {
                return .committed(made, branch: branch, changes: changes, pushed: transfer)
            }
        }
        return nil
    }

    private static func report(
        of call: [String],
        _ lines: [String]
    ) -> GitReport? {
        switch call[0] {
        case "status":
            status(lines).map(GitReport.status)
        // `git show` starts with the commit, which a diff's reader does not know.
        case "diff", "diff-tree":
            (stat(lines) ?? patch(lines)).map(GitReport.changes)
        case "log", "reflog":
            log(lines).map(GitReport.log)
        case "commit", "cherry-pick", "revert":
            committed(lines)
        case "branch":
            branches(lines).map(GitReport.branches)
        case "checkout", "switch":
            switched(lines)
        case "push", "pull", "fetch", "merge":
            transfer(lines).map(GitReport.transfer)
        case "worktree" where call.dropFirst().first == "list":
            worktrees(lines).map(GitReport.worktrees)
        default:
            nil
        }
    }

    // MARK: Status

    private static func status(_ lines: [String]) -> Status? {
        var status = Status()
        if lines.contains(where: { $0.hasPrefix("On branch ") || $0.hasPrefix("HEAD detached ") }) {
            return longStatus(lines)
        }
        for line in lines where !line.isEmpty {
            if line.hasPrefix("## ") {
                guard let match = line.wholeMatch(of: /## (?:No commits yet on )?(\S+?)(?:\.\.\.(\S+))?(?: \[(.*)\])?/) else { return nil }

                status.branch   = String(match.1)
                status.upstream = match.2.map(String.init)
                let distance    = match.3.map(String.init) ?? ""
                status.ahead    = distance.firstMatch(of: /ahead (\d+)/).flatMap { Int($0.1) } ?? 0
                status.behind   = distance.firstMatch(of: /behind (\d+)/).flatMap { Int($0.1) } ?? 0
                continue
            }
            guard let match = line.wholeMatch(of: /([ MADRCUT?!])([ MADRCUT?!]) (.+)/) else { return nil }

            let (index, tree, path) = (String(match.1), String(match.2), String(match.3))
            if index == "?" {
                status.untracked.append(File(code: "?", path: path))
            } else if index == "U" || tree == "U" || index + tree == "AA" || index + tree == "DD" {
                status.conflicted.append(File(code: "U", path: path))
            } else if index != "!" {
                if index != " " { status.staged.append(File(code: index, path: path)) }
                if tree != " " { status.changed.append(File(code: tree, path: path)) }
            }
        }
        return status
    }

    private static func longStatus(_ lines: [String]) -> Status? {
        var status = Status()
        var section: WritableKeyPath<Status, [File]>?
        let codes = [
            "modified": "M", "new file": "A", "deleted": "D", "renamed": "R", "copied": "C", "typechange": "T",
            "both modified": "U", "both added": "U", "both deleted": "U", "added by us": "U", "added by them": "U",
            "deleted by us": "U", "deleted by them": "U",
        ]
        let known = [
            "Your branch is up to date", "Your branch and ", "and have ", "nothing to commit", "nothing added to commit",
            "no changes added to commit", "No commits yet", "You have unmerged paths", "All conflicts fixed", "It took ", "Untracked files not listed",
        ]
        for line in lines {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.isEmpty || text.hasPrefix("(") { continue }

            if let file = section, line.hasPrefix("\t") {
                if file == \Status.untracked {
                    status.untracked.append(File(code: "?", path: text))
                    continue
                }
                guard let match = text.wholeMatch(of: /([a-z ]+):\s+(.+)/), let code = codes[String(match.1)] else { return nil }

                status[keyPath: file].append(File(code: code, path: String(match.2)))
                continue
            }
            section = nil
            switch text {
            case "Changes to be committed:":       section = \.staged
            case "Changes not staged for commit:": section = \.changed
            case "Untracked files:":               section = \.untracked
            case "Unmerged paths:":                section = \.conflicted
            default:
                if let match = text.wholeMatch(of: /(?:On branch|HEAD detached (?:at|from)) (\S+)/) {
                    status.branch = String(match.1)
                } else if let match = text.wholeMatch(of: /Your branch is (ahead of|behind) '(.+)' by (\d+) commits?.*/) {
                    status.upstream = String(match.2)
                    let count = Int(match.3) ?? 0
                    if match.1 == "behind" { status.behind = count } else { status.ahead = count }
                } else if let match = text.wholeMatch(of: /and have (\d+) and (\d+) different commits each.*/) {
                    status.ahead  = Int(match.1) ?? 0
                    status.behind = Int(match.2) ?? 0
                } else if !known.contains(where: text.hasPrefix) {
                    return nil
                }
                if let match = text.firstMatch(of: /with '(.+)'/) { status.upstream = String(match.1) }
            }
        }
        return status
    }

    // MARK: Changes

    /// `--stat` or `--numstat`.
    private static func stat(_ lines: [String]) -> Changes? {
        var changes = Changes(files: [])
        for line in lines where !line.trimmingCharacters(in: .whitespaces).isEmpty {
            if let match = line.wholeMatch(of: /\s*(\d+ files? changed.*)/) {
                changes.summary = String(match.1)
            } else if let change = change(line) {
                changes.files.append(change)
            } else {
                return nil
            }
        }
        return changes.files.isEmpty && changes.summary == nil ? nil : changes
    }

    private static func change(_ line: String) -> Change? {
        if let match = line.wholeMatch(of: /(\d+|-)\t(\d+|-)\t(.+)/) {
            guard let added = Int(match.1), let removed = Int(match.2) else {
                return Change(path: String(match.3), additions: nil, deletions: nil, total: nil, share: 0)
            }
            return Change(path: String(match.3), additions: added, deletions: removed)
        }
        if let match = line.wholeMatch(of: /\s*(\S.*?)\s+\|\s+Bin.*/) {
            return Change(path: String(match.1), additions: nil, deletions: nil, total: nil, share: 0)
        }
        guard let match = line.wholeMatch(of: /\s*(\S.*?)\s+\|\s+(\d+) ?(\+*)(-*)/), let total = Int(match.2) else { return nil }

        let (added, removed) = (match.3.count, match.4.count)
        // A long graph is drawn to scale, and then its signs count nothing.
        if added + removed == total { return Change(path: String(match.1), additions: added, deletions: removed) }
        guard added + removed > 0 else { return nil }

        return Change(
            path     : String(match.1),
            additions: removed == 0 ? total : nil,
            deletions: added == 0 ? total : nil,
            total    : total,
            share    : Double(added) / Double(added + removed)
        )
    }

    /// A whole diff, its lines counted.
    private static func patch(_ lines: [String]) -> Changes? {
        var files: [Change] = []
        var path: String?
        var added    = 0
        var removed  = 0
        var isBinary = false
        // What is left of the hunk, so a removed `-- comment` is no header.
        var old = 0
        var new = 0

        func endFile() {
            guard let path else { return }

            files.append(isBinary
                ? Change(path: path, additions: nil, deletions: nil, total: nil, share: 0)
                : Change(path: path, additions: added, deletions: removed))
        }
        for line in lines {
            if old > 0 || new > 0 {
                switch line.first {
                case "+": added += 1; new -= 1
                case "-": removed += 1; old -= 1
                case "\\": break
                case " ", nil: old -= 1; new -= 1
                default: return nil
                }
                continue
            }
            if let match = line.wholeMatch(of: /diff --(?:git a\/.* b\/|cc |combined )(.+)/) {
                endFile()
                path     = String(match.1)
                added    = 0
                removed  = 0
                isBinary = false
            } else if let match = line.prefixMatch(of: /@@ -\d+(?:,(\d+))? \+\d+(?:,(\d+))? @@/) {
                guard path != nil else { return nil }

                old = match.1.map { Int($0) ?? 0 } ?? 1
                new = match.2.map { Int($0) ?? 0 } ?? 1
            } else if line.hasPrefix("Binary files ") || line.hasPrefix("GIT binary patch") {
                isBinary = true
            } else if path == nil, !line.isEmpty {
                return nil
            }
        }
        // One that ends in the middle was cut.
        guard path != nil, old <= 0, new <= 0 else { return nil }

        endFile()
        return Changes(files: files)
    }

    // MARK: Commits

    private static func log(_ lines: [String]) -> [Commit]? {
        var commits: [Commit] = []
        if lines.first(where: { !$0.isEmpty })?.hasPrefix("commit ") == true {
            for line in lines where !line.isEmpty {
                if let match = line.wholeMatch(of: /commit ([0-9a-f]{7,40})(?: \((.+)\))?/) {
                    commits.append(Commit(hash: String(match.1.prefix(7)), subject: "", refs: match.2.map(String.init)))
                } else if commits.isEmpty {
                    return nil
                } else if let match = line.wholeMatch(of: /Author:\s+(.+?)(?:\s+<.*>)?/) {
                    commits[commits.count - 1].author = String(match.1)
                } else if let match = line.wholeMatch(of: /Date:\s+(.+)/) {
                    commits[commits.count - 1].date = shortDate(String(match.1))
                } else if line.hasPrefix("    ") {
                    if commits[commits.count - 1].subject.isEmpty {
                        commits[commits.count - 1].subject = line.trimmingCharacters(in: .whitespaces)
                    }
                } else if !line.hasPrefix("Merge: ") {
                    return nil
                }
            }
            return commits
        }
        for line in lines where !line.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let match = line.wholeMatch(of: /[*|\/\\_ ]*([0-9a-f]{7,40}) (?:\(([^)]*(?:->|, |tag: |\/)[^)]*)\) )?(.+)/) else {
                // The lines that only join the branches of a graph.
                if line.wholeMatch(of: /[*|\/\\_ ]+/) != nil { continue }
                return nil
            }

            commits.append(Commit(hash: String(match.1.prefix(7)), subject: String(match.3), refs: match.2.map(String.init)))
        }
        return commits.isEmpty ? nil : commits
    }

    /// `Wed Dec 23 16:47:26 2026 +0100` as `Dec 23, 2026`; any other date as it is.
    private static func shortDate(_ date: String) -> String {
        date.wholeMatch(of: /\w{3} (\w{3}) +(\d+) [\d:]+ (\d{4})(?: .*)?/).map { "\($0.1) \($0.2), \($0.3)" } ?? date
    }

    private static func committed(_ lines: [String]) -> GitReport? {
        var commit : Commit?
        var branch  = ""
        var changes: String?
        for line in lines where !line.isEmpty {
            if commit == nil, let match = line.wholeMatch(of: /\[(.+?)(?: \(root-commit\))? ([0-9a-f]{7,40})\] (.+)/) {
                branch = String(match.1)
                commit = Commit(hash: String(match.2.prefix(7)), subject: String(match.3))
            } else if let match = line.wholeMatch(of: /\s*(\d+ files? changed.*)/) {
                changes = String(match.1)
            } else if line.prefixMatch(of: /\s+(?:Author|Date|create mode|delete mode|rename|copy|rewrite|mode change)/) == nil {
                return nil
            }
        }
        return commit.map { .committed($0, branch: branch, changes: changes) }
    }

    // MARK: Branches

    private static func branches(_ lines: [String]) -> [Branch]? {
        let written = lines.filter { !$0.isEmpty }
        // `--show-current` says only the name.
        if written.count == 1, !written[0].contains(" ") { return [Branch(name: written[0], isCurrent: true)] }

        var branches: [Branch] = []
        for line in written {
            guard let match = line.wholeMatch(of: /([*+ ]) (\(.+?\)|\S+)(?: +(?:-> \S+|[0-9a-f]{7,40} .*))?/) else { return nil }

            branches.append(Branch(name: String(match.2), isCurrent: match.1 == "*"))
        }
        return branches.isEmpty ? nil : branches
    }

    private static func worktrees(_ lines: [String]) -> [Worktree]? {
        var worktrees: [Worktree] = []
        for line in lines where !line.isEmpty {
            guard let match = line.wholeMatch(of: /(\/.*?) +(?:\(bare\)|([0-9a-f]{7,40}) (?:\[(.+?)\]|\(detached HEAD\)))(?: locked| prunable)*/) else { return nil }

            worktrees.append(Worktree(path: String(match.1), hash: match.2.map { String($0.prefix(7)) }, branch: match.3.map(String.init)))
        }
        return worktrees.isEmpty ? nil : worktrees
    }

    private static func switched(_ lines: [String]) -> GitReport? {
        var found: GitReport?
        for line in lines where !line.isEmpty {
            if let match = line.wholeMatch(of: /(Switched to branch|Switched to a new branch|Already on|Switched to and reset branch) '(.+)'/) {
                found = .switched(to: String(match.2), isNew: match.1 == "Switched to a new branch")
            } else if line.prefixMatch(of: /(?:Your branch |  \(use |[MADRT]\t|and have |[Bb]ranch '.+' set up to track|Previous HEAD position)/) == nil {
                return nil
            }
        }
        return found
    }

    // MARK: Remotes

    private static func transfer(_ lines: [String]) -> Transfer? {
        var transfer = Transfer()
        var stats: [String] = []
        for line in lines where !line.trimmingCharacters(in: .whitespaces).isEmpty {
            if let match = line.wholeMatch(of: /(?:To|From) (\S+)/) {
                transfer.remote = String(match.1)
            } else if let match = line.wholeMatch(of: /\s*[*+=\-]?\s+([0-9a-f]{7,40}\.{2,3}[0-9a-f]{7,40})\s+(\S+)\s+-> (\S+)(?:\s+\(.*\))?/) {
                transfer.updates.append(.init(range: String(match.1), from: String(match.2), to: String(match.3)))
            } else if let match = line.wholeMatch(of: /\s*\*\s+(?:\[(.+?)\]|branch)\s+(\S+)\s+-> (\S+)/) {
                // What a pull fetched for itself is no news.
                if match.3 != "FETCH_HEAD" {
                    transfer.updates.append(.init(range: match.1.map(String.init) ?? "branch", from: String(match.2), to: String(match.3)))
                }
            } else if let match = line.wholeMatch(of: /Updating ([0-9a-f]+\.\.[0-9a-f]+)/) {
                if transfer.updates.isEmpty { transfer.updates.append(.init(range: String(match.1), from: "remote", to: "local")) }
            } else if line.hasPrefix("Everything up-to-date") || line.hasPrefix("Already up to date") {
                transfer.isUpToDate = true
            } else if line.wholeMatch(of: /\s*\d+ files? changed.*/) != nil || change(line) != nil {
                stats.append(line)
            } else if line.prefixMatch(of: /(?:remote:|Enumerating |Counting |Compressing |Writing |Delta |Total |Unpacking |Receiving |Resolving |Fast-forward|Merge made|[Bb]ranch '.+' set up|\s+(?:create|delete) mode |\s+rename )/) == nil {
                return nil
            }
        }
        transfer.changes = stats.isEmpty ? nil : stat(stats)
        return transfer.updates.isEmpty && transfer.changes == nil && !transfer.isUpToDate ? nil : transfer
    }
}

private nonisolated extension GitReport.Change {

    init(
        path     : String,
        additions: Int,
        deletions: Int
    ) {
        let total = additions + deletions
        self.init(
            path     : path,
            additions: additions,
            deletions: deletions,
            total    : total,
            share    : total == 0 ? 0 : Double(additions) / Double(total)
        )
    }
}
