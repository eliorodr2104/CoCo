import Foundation

nonisolated extension NSString {

    /// Where the bracket is that goes with the one at a place, if both are in a part of the text.
    func bracket(matching place: Int, in part: NSRange) -> Int? {
        // Each has the other one as far from the end as it is from the start.
        let brackets = Array("([{}])".utf16)
        guard NSLocationInRange(place, part), let index = brackets.firstIndex(of: character(at: place)) else { return nil }

        let one   = brackets[index]
        let other = brackets[brackets.count - 1 - index]
        let step  = index < brackets.count / 2 ? 1 : -1
        var depth = 0
        var at    = place
        while NSLocationInRange(at, part) {
            let unit = character(at: at)
            if unit == one { depth += 1 } else if unit == other { depth -= 1 }
            if depth == 0 { return at }
            at += step
        }
        return nil
    }
}
