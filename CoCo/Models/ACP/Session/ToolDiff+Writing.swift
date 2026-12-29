import Foundation

/// Writes the patch of an edit from what each agent tells of it. Done by the clients, off the main actor.
nonisolated extension ToolDiff {

    /// The result of Claude's `Edit` or `Write`. A new file has no patch, only its content.
    static func patch(claudeResult result: JSONValue?) -> String? {
        guard let path = result?["filePath"]?.stringValue else { return nil }

        var writer = Writer()
        writer.open(path)
        let hunks = result?["structuredPatch"]?.arrayValue ?? []
        for hunk in hunks {
            writer.beginHunk(
                old: (hunk["oldStart"]?.intValue ?? 0, hunk["oldLines"]?.intValue ?? 0),
                new: (hunk["newStart"]?.intValue ?? 0, hunk["newLines"]?.intValue ?? 0)
            )
            for line in hunk["lines"]?.arrayValue ?? [] { writer.add(signed: Substring(line.stringValue ?? "")) }
        }
        if hunks.isEmpty, result?["type"]?.stringValue == "create", let content = result?["content"]?.stringValue {
            writer.addWhole(content, sign: "+")
        }
        return writer.patch
    }

    /// The `changes` of Codex's `fileChange`: the `diff` of a file that is new or gone is its content.
    static func patch(codexChanges changes: [JSONValue]) -> String? {
        var writer = Writer()
        for change in changes {
            guard let path = change["path"]?.stringValue, let diff = change["diff"]?.stringValue else { continue }

            writer.open(path)
            switch change["kind"]?["type"]?.stringValue {
            case "add":    writer.addWhole(diff, sign: "+")
            case "delete": writer.addWhole(diff, sign: "-")
            default:       writer.add(unified: diff)
            }
        }
        return writer.patch
    }

    /// The `diff` entries of an ACP tool call's `content`, each a text before and after.
    static func patch(acpContent content: JSONValue?) -> String? {
        var writer = Writer()
        for entry in content?.arrayValue ?? [] where entry["type"]?.stringValue == "diff" {
            guard let path = entry["path"]?.stringValue, let new = entry["newText"]?.stringValue else { continue }

            writer.open(path)
            if let old = entry["oldText"]?.stringValue {
                writer.add(from: old, to: new)
            } else {
                writer.addWhole(new, sign: "+")
            }
        }
        return writer.patch
    }

    /// Lines without their ends. By bytes: to Swift "\r\n" is one character, and no line end.
    private static func lines(of text: String) -> [Substring] {
        var lines = text.utf8.split(separator: 0x0A, omittingEmptySubsequences: false).map { line in
            Substring(line.last == 0x0D ? line.dropLast() : line)
        }
        if lines.last?.isEmpty == true { lines.removeLast() }
        return lines
    }

    /// Takes lines until `keptBytes` are full, and from there on only counts them.
    private struct Writer {

        private var text    = ""
        private var path    : String?
        private var hasLines = false
        private var isFull  = false
        private var leftOut = (lines: 0, added: 0, removed: 0)

        /// Nil when nothing changed.
        var patch: String? {
            guard hasLines else { return nil }
            guard leftOut.lines > 0 else { return text }

            return text + ToolDiff.leftOutMark(lines: leftOut.lines, added: leftOut.added, removed: leftOut.removed)
        }

        /// Several entries in a row can be about one file.
        mutating func open(_ path: String) {
            guard path != self.path else { return }

            self.path = path
            let name  = path.replacing(/\s*\n\s*/, with: " ")
            write("\(ToolDiff.fileMark)\(name) b/\(name)\n--- a/\(name)\n+++ b/\(name)\n")
        }

        mutating func beginHunk(old: (start: Int, count: Int), new: (start: Int, count: Int)) {
            write("@@ -\(old.start),\(old.count) +\(new.start),\(new.count) @@\n")
        }

        mutating func add(signed line: Substring) {
            guard let sign = line.first, "+- ".contains(sign) else { return }

            hasLines = true
            let words = line.utf8.count > ToolDiff.keptColumns && line.count > ToolDiff.keptColumns
                ? line.prefix(ToolDiff.keptColumns) + "…"
                : line
            if !isFull { write("\(words)\n") }
            guard isFull else { return }

            leftOut.lines   += 1
            leftOut.added   += sign == "+" ? 1 : 0
            leftOut.removed += sign == "-" ? 1 : 0
        }

        mutating func addWhole(_ content: String, sign: String) {
            let lines = ToolDiff.lines(of: content)
            guard !lines.isEmpty else { return }

            beginHunk(old: sign == "-" ? (1, lines.count) : (0, 0), new: sign == "+" ? (1, lines.count) : (0, 0))
            add(lines, sign: sign)
        }

        mutating func add(unified diff: String) {
            var isInHunk = false
            for line in ToolDiff.lines(of: diff) {
                if line.hasPrefix("@@") {
                    isInHunk = true
                    write("\(line.prefix(ToolDiff.keptColumns))\n")
                } else if isInHunk {
                    add(signed: line)
                }
            }
        }

        /// The lines that differ, with three around them.
        mutating func add(from old: String, to new: String) {
            let old    = ToolDiff.lines(of: old)
            let new    = ToolDiff.lines(of: new)
            let start  = zip(old, new).prefix { $0 == $1 }.count
            let end    = zip(old.dropFirst(start).reversed(), new.dropFirst(start).reversed()).prefix { $0 == $1 }.count
            let gone   = old[start..<(old.count - end)]
            let come   = new[start..<(new.count - end)]
            guard !gone.isEmpty || !come.isEmpty else { return }

            let around = 3
            let first  = max(0, start - around)
            var steps  = old[first..<start].map { (sign: " ", text: $0) }
            // ponytail: comparing is quadratic at worst, so a longer change is shown as all of it replaced.
            if gone.count <= 400, come.count <= 400 {
                let change   = Array(come).difference(from: Array(gone))
                let removals = Set(change.removals.map(\.place))
                let additions = Set(change.insertions.map(\.place))
                var (i, j) = (0, 0)
                while i < gone.count || j < come.count {
                    if removals.contains(i) {
                        steps.append(("-", gone[gone.startIndex + i]))
                        i += 1
                    } else if additions.contains(j) {
                        steps.append(("+", come[come.startIndex + j]))
                        j += 1
                    } else {
                        steps.append((" ", gone[gone.startIndex + i]))
                        i += 1
                        j += 1
                    }
                }
            } else {
                steps += gone.map { ("-", $0) } + come.map { ("+", $0) }
            }
            steps += old[(old.count - end)...].prefix(around).map { (" ", $0) }

            let changed = steps.indices.filter { steps[$0].sign != " " }
            var place   = (old: first + 1, new: first + 1)
            var next    = 0
            var index   = 0
            while next < changed.count {
                // One hunk, up to a change that is too far from the one before.
                let from = max(index, changed[next] - around)
                while next + 1 < changed.count, changed[next + 1] - changed[next] <= 2 * around { next += 1 }
                let hunk = steps[from..<min(steps.count, changed[next] + around + 1)]
                // All that lies between two hunks is the same in both.
                place.old += from - index
                place.new += from - index
                let count  = (old: hunk.count { $0.sign != "+" }, new: hunk.count { $0.sign != "-" })
                beginHunk(old: (place.old, count.old), new: (place.new, count.new))
                for step in hunk { add([step.text], sign: step.sign) }
                place.old += count.old
                place.new += count.new
                index      = hunk.endIndex
                next      += 1
            }
        }

        private mutating func add(_ lines: some Sequence<Substring>, sign: String) {
            for line in lines { add(signed: isFull ? Substring(sign) : sign + line) }
        }

        private mutating func write(_ words: String) {
            guard !isFull, text.utf8.count + words.utf8.count <= ToolDiff.keptBytes else {
                isFull = true
                return
            }
            text += words
        }
    }
}

nonisolated private extension CollectionDifference.Change {

    var place: Int {
        switch self {
        case .insert(let offset, _, _), .remove(let offset, _, _): offset
        }
    }
}
