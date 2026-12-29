import Foundation

/// What an edit changed, line by line. It is kept with its step as the text of a patch, which `ToolDiff+Writing` writes
/// no longer than `keptBytes`, and read from there when the step is shown.
nonisolated struct ToolDiff: Sendable, Hashable {

    struct Line: Sendable, Hashable {

        enum Kind: Sendable, Hashable {
            case file
            /// Something between the lines before and after it is not shown.
            case gap
            case context
            case addition
            case deletion
        }

        let kind: Kind
        /// Without the sign before it.
        let text: String
    }

    /// The most of a patch that is kept, as every one of them is saved with the chat.
    static let keptBytes  = 8_000
    static let keptColumns = 400
    /// The most lines a step shows; Copy has all that were kept.
    static let shownLines = 30

    let lines  : [Line]
    /// Lines of the whole edit, those that were not kept too.
    let added  : Int
    let removed: Int
    /// How many lines were not kept.
    let leftOut: Int

    /// Nil when `patch` is none of ours.
    init?(_ patch: String) {
        guard patch.hasPrefix(Self.fileMark) else { return nil }

        var lines   : [Line] = []
        var isHeader = false
        var leftOut  = (lines: 0, added: 0, removed: 0)
        for line in patch.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix(Self.fileMark) {
                isHeader = true
            } else if line.hasPrefix("@@") {
                if !isHeader { lines.append(Line(kind: .gap, text: "")) }
                isHeader = false
            } else if isHeader {
                if line.hasPrefix("+++ b/") { lines.append(Line(kind: .file, text: String(line.dropFirst(6)))) }
            } else if let match = line.wholeMatch(of: /… (\d+) more lines \(\+(\d+) −(\d+)\)/) {
                leftOut = (Int(match.1) ?? 0, Int(match.2) ?? 0, Int(match.3) ?? 0)
            } else if let kind: Line.Kind = switch line.first {
                case "+": .addition
                case "-": .deletion
                case " ": .context
                default:  nil
            } {
                lines.append(Line(kind: kind, text: String(line.dropFirst())))
            }
        }
        self.lines   = lines
        self.leftOut = leftOut.lines
        added        = lines.count { $0.kind == .addition } + leftOut.added
        removed      = lines.count { $0.kind == .deletion } + leftOut.removed
    }

    static let fileMark = "diff --git a/"

    static func leftOutMark(lines: Int, added: Int, removed: Int) -> String {
        "… \(lines) more lines (+\(added) −\(removed))"
    }
}
