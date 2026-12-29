import Foundation

/// By whole characters, where CodeEditTextView takes an emoji for one unit of the text and cuts it in two.
nonisolated extension NSString {

    /// What ⌥ and an arrow goes over: up to the next word, and that word.
    func word(from place: Int, isForward: Bool) -> NSRange {
        let rest = isForward ? NSRange(location: place, length: length - place) : NSRange(location: 0, length: place)
        var end      = place
        var isInWord = false
        enumerateSubstrings(
            in     : rest,
            options: isForward ? .byComposedCharacterSequences : [.byComposedCharacterSequences, .reverse]
        ) { character, range, _, stop in
            let isPart = character?.first.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false
            guard isPart || !isInWord else {
                stop.pointee = true
                return
            }

            isInWord = isPart
            end      = isForward ? range.upperBound : range.location
        }
        return NSRange(location: min(place, end), length: abs(end - place))
    }

    /// The same range, in this text and between its characters.
    func whole(_ range: NSRange) -> NSRange {
        let start = min(max(range.location, 0), length)
        let end   = min(max(range.upperBound, start), length)
        let first = start < length ? rangeOfComposedCharacterSequence(at: start).location : start
        guard start < end else { return NSRange(location: first, length: 0) }

        return NSRange(location: first, length: rangeOfComposedCharacterSequence(at: end - 1).upperBound - first)
    }
}
