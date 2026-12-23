import Foundation

/// What a command printed, line by line: what went well, what did not, and the line that sums it up.
nonisolated struct ToolOutcome: Sendable, Hashable {

    enum Mark: Sendable, Hashable {
        case passed
        case failed
        case plain
    }

    struct Line: Sendable, Hashable {
        let mark: Mark
        /// Without the tick or the cross it was printed with.
        let text: String
    }

    /// The last ones, as many as a step shows.
    let lines : [Line]
    /// Earlier ones that are not among them.
    let hidden: Int
    /// Of all the lines but the one that sums up.
    let passed: Int
    let failed: Int
    /// The last line, when it is about the whole and there are others.
    let summary: String?

    init(
        _ output : String,
        isFailure: Bool
    ) {
        var all = output.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { Self.line(String($0), isFailure: isFailure) }
        if !isFailure, all.count > 1, let last = all.last, Self.sumsUp(last.text) {
            summary = last.text
            all.removeLast()
        } else {
            summary = nil
        }
        passed = all.count { $0.mark == .passed }
        failed = all.count { $0.mark == .failed }
        hidden = max(0, all.count - ToolStep.shownOutputLines)
        lines  = Array(all.suffix(ToolStep.shownOutputLines))
    }

    private static func line(_ printed: String, isFailure: Bool) -> Line {
        let text = printed.count > ToolStep.shownLineLength ? printed.prefix(ToolStep.shownLineLength) + "…" : printed
        if let match = text.wholeMatch(of: /\s*(?:[✔✓√]\u{FE0E}?|PASS(?:ED)?\b|\[ok\]|ok(?= \d))\s*(.*)/) {
            return Line(mark: .passed, text: String(match.1))
        }
        if let match = text.wholeMatch(of: /\s*(?:[✘✗✖×]\u{FE0E}?|FAIL(?:ED)?\b|not ok(?= \d))\s*(.*)/) {
            return Line(mark: .failed, text: String(match.1))
        }
        return Line(mark: isFailure && ToolFailure.isError(text) ? .failed : .plain, text: text)
    }

    private static func sumsUp(_ line: String) -> Bool {
        line.firstMatch(of: /(?i)\b\d+ (?:tests?|specs?|suites?|files?|warnings?|errors?|passed|passing|failed|packages?)\b|\b(?:succeeded|complete!|completed|finished|done in)\b/) != nil
    }
}
