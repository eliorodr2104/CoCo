import Foundation

/// The lines some selections are in, to be moved in or out by a step, or made comments and back.
///
/// Blank ones are left as they are, unless there are no others.
nonisolated struct LineBlock {

    private struct Line {
        /// Without the break that ends it.
        let range: NSRange
        /// Without the white around it either.
        let words: NSRange
    }

    private static let ink = CharacterSet.whitespaces.inverted

    private let text : NSString
    private let lines: [Line]

    init(_ selections: [NSRange], in text: NSString) {
        var lines: [Line] = []
        for selection in selections.sorted(by: { $0.location < $1.location }) {
            var place = selection.location
            repeat {
                var start = 0, next = 0, end = 0
                text.getLineStart(&start, end: &next, contentsEnd: &end, for: NSRange(location: place, length: 0))
                let range = NSRange(location: start, length: end - start)
                let first = text.rangeOfCharacter(from: Self.ink, range: range)
                let last  = text.rangeOfCharacter(from: Self.ink, options: .backwards, range: range)
                // Two carets may be in one line.
                if start > lines.last?.range.location ?? -1 {
                    let isBlank = first.location == NSNotFound
                    lines.append(Line(range: range, words: isBlank ? NSRange(location: end, length: 0) : NSUnionRange(first, last)))
                }
                place = next
                // One that is selected up to its start is not meant.
            } while place < selection.upperBound
        }
        let written = lines.filter { $0.words.length > 0 }
        self.text   = text
        self.lines  = written.isEmpty ? lines : written
    }

    func movedIn(by step: String) -> [TextEdit] {
        lines.map { TextEdit(range: NSRange(location: $0.range.location, length: 0), text: step) }
    }

    /// By a tab, or by as many spaces as there are of `width`.
    func movedOut(by width: Int) -> [TextEdit] {
        lines.compactMap { line in
            let white = text.range(of: "\\t| {1,\(width)}", options: [.regularExpression, .anchored], range: line.range)
            return white.location == NSNotFound ? nil : TextEdit(range: white, text: "")
        }
    }

    /// Puts each line between two marks, or takes them away when each has them. The second may be empty.
    func commented(from open: String, to close: String) -> [TextEdit] {
        let opening = (open as NSString).length
        let closing = (close as NSString).length
        guard opening > 0 else { return [] }

        let areComments = lines.allSatisfy { line in
            let words = text.substring(with: line.words)
            return line.words.length >= opening + closing && words.hasPrefix(open) && words.hasSuffix(close)
        }
        return lines.flatMap { line in
            let edits = areComments ? [
                TextEdit(range: NSRange(location: line.words.location, length: opening), text: ""),
                TextEdit(range: NSRange(location: line.words.upperBound - closing, length: closing), text: ""),
            ] : [
                TextEdit(range: NSRange(location: line.range.location, length: 0), text: open),
                TextEdit(range: NSRange(location: line.range.upperBound, length: 0), text: close),
            ]
            return closing > 0 ? edits : [edits[0]]
        }
    }
}
