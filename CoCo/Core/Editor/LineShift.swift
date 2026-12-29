import Foundation

/// The lines from the first selection to the last, to be written twice or to change places with the line beside them.
nonisolated struct LineShift {

    struct Change: Hashable {
        let edits     : [TextEdit]
        /// What is selected then.
        let selections: [NSRange]
    }

    let text      : NSString
    /// In order and apart, at least one.
    let selections: [NSRange]

    /// With the break that ends the last.
    private var lines: NSRange {
        text.lineRange(for: NSUnionRange(selections[0], selections[selections.count - 1]))
    }

    /// Writes one selection again after itself, or else the lines of the carets again under them.
    func duplicated(lineBreak: String) -> Change {
        if selections.count == 1, selections[0].length > 0 {
            let range = selections[0]
            return Change(
                edits     : [TextEdit(range: NSRange(location: range.upperBound, length: 0), text: text.substring(with: range))],
                selections: [NSRange(location: range.upperBound, length: range.length)]
            )
        }
        let block = lines
        let words = text.substring(with: block)
        // The last line of a file may have no break to set the copy apart.
        let copy  = words.last?.isNewline == true ? words : lineBreak + words
        return Change(
            edits     : [TextEdit(range: NSRange(location: block.upperBound, length: 0), text: copy)],
            selections: selections.map { NSRange(location: $0.location + (copy as NSString).length, length: $0.length) }
        )
    }

    /// Nil where there is no line to change places with.
    func moved(up: Bool) -> Change? {
        let block = lines
        let first : NSRange
        let second: NSRange
        if up {
            guard block.location > 0 else { return nil }

            first  = text.lineRange(for: NSRange(location: block.location - 1, length: 0))
            second = block
        } else {
            // Behind a break at the very end there is a line with nothing in it.
            guard block.upperBound < text.length || text.substring(with: block).last?.isNewline == true else { return nil }

            first  = block
            second = text.lineRange(for: NSRange(location: block.upperBound, length: 0))
        }
        var top    = text.substring(with: first)
        var bottom = text.substring(with: second)
        // The break stays between them where the lower one has none.
        if bottom.last?.isNewline != true, let lineBreak = top.last {
            top.removeLast()
            bottom.append(lineBreak)
        }
        let delta = up ? -first.length : (bottom as NSString).length
        return Change(
            edits     : [TextEdit(range: NSUnionRange(first, second), text: bottom + top)],
            selections: selections.map {
                let location = $0.location + delta
                return NSRange(location: location, length: min($0.length, text.length - location))
            }
        )
    }
}
