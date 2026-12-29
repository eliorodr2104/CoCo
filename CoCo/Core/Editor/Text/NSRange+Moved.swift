import Foundation

nonisolated extension NSRange {

    /// Where the same characters are after an edit that left `edited` new, and the text longer by `delta`.
    func moved(over edited: NSRange, by delta: Int) -> NSRange {
        let start  = edited.location
        // The end of what was replaced, in the text before it.
        let oldEnd = edited.location + edited.length - delta
        let end    = location + length
        if oldEnd <= location { return NSRange(location: location + delta, length: length) }
        if start >= end { return self }

        let newStart = Swift.min(location, start)
        let newEnd   = end >= oldEnd ? end + delta : start + edited.length
        return NSRange(location: newStart, length: Swift.max(newEnd - newStart, 0))
    }

    /// Where they are after some edits. A caret at the end of what was replaced stays behind it.
    func moved(over edits: [TextEdit]) -> NSRange {
        edits.reversed().reduce(self) { range, edit in
            let length = (edit.text as NSString).length
            return range.moved(
                over: NSRange(location: edit.range.location, length: length),
                by  : length - edit.range.length
            )
        }
    }

    /// Where a selection in `text` is after some edits of it. `moved(over:)` takes in all that is new in its place, and the
    /// next letter typed would write over that: an end of this one stays in its line, on its words where they still are.
    func selectionMoved(over edits: [TextEdit], of text: NSString) -> NSRange {
        /// Nil for an end that is in none of them.
        func place(_ end: Int) -> Int? {
            var delta = 0
            for edit in edits.prefix(while: { $0.range.location < end }) {
                if end < edit.range.upperBound {
                    return edit.range.location + delta + edit.text.place(of: end - edit.range.location, in: text.substring(with: edit.range))
                }
                delta += (edit.text as NSString).length - edit.range.length
            }
            return nil
        }
        let moved = moved(over: edits)
        let start = place(location) ?? moved.location
        let end   = length == 0 ? start : place(upperBound) ?? moved.upperBound
        return NSRange(location: start, length: Swift.max(end - start, 0))
    }

    /// Whether they have a character in common, or a place where one of them is empty.
    func meets(_ other: NSRange) -> Bool {
        length > 0 && other.length > 0
            ? location < other.upperBound && other.location < upperBound
            : location <= other.upperBound && other.location <= upperBound
    }
}

private nonisolated extension String {

    /// Where a place in the lines this took the place of is in it.
    func place(of offset: Int, in lines: String) -> Int {
        let old = TextLines(lines)
        let new = TextLines(self)
        guard new.count > 0 else { return 0 }

        let line    = old.numbers(of: NSRange(location: offset, length: 0)).lowerBound - 1
        let before  = old.slice(line..<(line + 1))
        let after   = new.slice(min(line, new.count - 1)..<min(line + 1, new.count))
        let column  = offset - before.startIndex
        let rest    = before.endIndex - offset
        let sameEnd = zip(before.reversed(), after.reversed()).prefix { $0 == $1 }.count
        let place = if zip(before, after).prefix(while: { $0 == $1 }).count >= column {
            after.startIndex + column
        } else if sameEnd >= rest {
            after.endIndex - rest
        } else {
            min(after.startIndex + column, after.endIndex - sameEnd)
        }
        return (self as NSString).whole(NSRange(location: place, length: 0)).location
    }
}
