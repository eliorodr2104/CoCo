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
}
