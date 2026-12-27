import Foundation

/// What a key does beside its own character: a line begins where the one before did, and brackets come in pairs.
nonisolated struct TypingAid {

    struct Change: Hashable {
        let edits    : [TextEdit]
        /// What is selected then.
        let selection: NSRange
    }

    private static let closing: [Character: Character] = ["(": ")", "[": "]", "{": "}"]

    let text     : NSString
    let selection: NSRange
    /// One step of indentation, and how many characters it takes.
    let step     : String
    let width    : Int
    /// Whether the line after a colon is further in too, as in Python.
    let hasBlocksAfterColon: Bool

    /// Before the caret, in its line.
    private var head: String {
        let start = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        return text.substring(with: NSRange(location: start, length: selection.location - start))
    }

    /// Before and after what is selected.
    private var neighbors: (before: Character?, after: Character?) {
        func character(at place: Int) -> Character? {
            guard place >= 0, place < text.length else { return nil }

            return text.substring(with: text.rangeOfComposedCharacterSequence(at: place)).first
        }
        return (character(at: selection.location - 1), character(at: selection.upperBound))
    }

    /// As far in as the line before, or a step further after what opens a block. The end of the block gets a line of its
    /// own, and a line that is left with nothing in it keeps no white.
    func newLine() -> Change {
        let head  = head
        let white = String(head.prefix(while: Self.isWhite))
        let last  = head.last { !Self.isWhite($0) }
        let close = last.flatMap { Self.closing[$0] }
        let isDeeper = close != nil || last == ":" && hasBlocksAfterColon

        let start = selection.location - (last == nil ? (head as NSString).length : 0)
        let line  = "\n" + white + (isDeeper ? step : "")
        return Change(
            edits    : [TextEdit(
                range: NSRange(location: start, length: selection.upperBound - start),
                text : line + (close != nil && neighbors.after == close ? "\n" + white : "")
            )],
            selection: NSRange(location: start + (line as NSString).length, length: 0)
        )
    }

    /// To the next column that is a whole number of steps.
    func tab() -> Change {
        let spaces = width - (head as NSString).length % width
        let white  = step == "\t" ? step : String(repeating: " ", count: spaces)
        return Change(
            edits    : [TextEdit(range: selection, text: white)],
            selection: NSRange(location: selection.location + (white as NSString).length, length: 0)
        )
    }

    /// Takes away both of a pair with nothing in it, or the white before a line back to the last whole step. Nil when it is
    /// one character as always.
    func backspace() -> Change? {
        guard selection.length == 0, let before = neighbors.before else { return nil }

        let range: NSRange
        if let close = Self.closing[before], close == neighbors.after {
            range = NSRange(location: selection.location - 1, length: 2)
        } else {
            let head = head
            guard step != "\t", !head.isEmpty, head.allSatisfy({ $0 == " " }) else { return nil }

            let count = (head.count - 1) % width + 1
            range = NSRange(location: selection.location - count, length: count)
        }
        return Change(edits: [TextEdit(range: range, text: "")], selection: NSRange(location: range.location, length: 0))
    }

    /// Puts what closes a bracket after it, or both around what is selected, and goes over one that is there already. Nil
    /// when only what was typed goes in.
    func bracket(_ typed: String) -> Change? {
        guard let bracket = typed.first, typed.count == 1 else { return nil }

        let next = neighbors.after
        if let close = Self.closing[bracket] {
            guard selection.length == 0 else {
                return Change(
                    edits    : [
                        TextEdit(range: NSRange(location: selection.location, length: 0), text: typed),
                        TextEdit(range: NSRange(location: selection.upperBound, length: 0), text: String(close)),
                    ],
                    selection: NSRange(location: selection.location + 1, length: selection.length)
                )
            }
            // It may be put before words for them to be in it.
            guard next.map({ $0.isWhitespace || ")]},;:.".contains($0) }) ?? true else { return nil }

            return Change(
                edits    : [TextEdit(range: selection, text: typed + String(close))],
                selection: NSRange(location: selection.location + 1, length: 0)
            )
        }
        guard selection.length == 0, bracket == next, Self.closing.values.contains(bracket) else { return nil }

        return Change(edits: [], selection: NSRange(location: selection.location + 1, length: 0))
    }

    private static func isWhite(_ character: Character) -> Bool {
        character == " " || character == "\t"
    }
}
