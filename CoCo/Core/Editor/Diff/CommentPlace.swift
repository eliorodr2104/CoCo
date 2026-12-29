import Foundation

/// Where the lines are by now that something was said of, and whether they are still what it was said of.
nonisolated struct CommentPlace: Sendable, Hashable {

    /// Lines of so many words are not some of many like them, and are looked for all over the text once they are gone from
    /// their place.
    private static let tellingWords = 3

    /// The lines, whole, or the place they were at where none of them are left.
    let range     : NSRange
    /// Less than half of what they said is left.
    let isOutdated: Bool

    /// Looks for `code` around the place it is taken to be at.
    init(
        of code   : String,
        near place: NSRange,
        in text   : NSString
    ) {
        let start = min(max(place.location, 0), text.length)
        let near  = NSRange(location: start, length: min(max(place.length, 0), text.length - start))
        let lines = text.lineRange(for: near)
        let words = Self.words(of: code)
        // Of few words, they are only looked for beside it, where they are once they were taken out and put back.
        let reach = words.count >= Self.tellingWords ? text.length : (code as NSString).length + 2
        let found = Self.nearest(code, to: start, in: text, from: lines.location, to: lines.upperBound)
            ?? (near.length > 0 || code.isEmpty ? Self.rest(of: code, words, in: lines, of: text) : nil)
            ?? Self.nearest(code, to: start, in: text, from: max(start - reach, 0), to: min(near.upperBound + reach, text.length))
        range      = found ?? near
        isOutdated = found == nil
    }

    /// The same lines as they are in a part of the text: those that are nearest to the place.
    private static func nearest(
        _ code    : String,
        to place  : Int,
        in text   : NSString,
        from start: Int,
        to end    : Int
    ) -> NSRange? {
        /// How much is between them and the place.
        func distance(of lines: NSRange) -> Int { max(lines.location - place, place - lines.upperBound, 0) }

        let code = code.trimmingCharacters(in: .newlines)
        var best: NSRange?
        var next = start
        while true {
            let found = text.range(of: code, options: .literal, range: NSRange(location: next, length: end - next))
            guard found.location != NSNotFound else { return best }

            next = found.upperBound
            let lines = text.lineRange(for: found)
            // Not a part of longer ones.
            guard lines.location == found.location, trimmed(text.substring(with: lines)) == trimmed(code) else { continue }
            // Those after this one are only further away.
            if let best, distance(of: best) <= distance(of: lines) { return best }

            best = lines
        }
    }

    /// What was made of them, if that is still most of them: those of `lines` that have something of theirs, with all that is
    /// between. Of lines without a word, such as a brace, it has to be all.
    private static func rest(
        of code : String,
        _ words : [Substring],
        in lines: NSRange,
        of text : NSString
    ) -> NSRange? {
        guard !words.isEmpty else { return trimmed(code) == trimmed(text.substring(with: lines)) ? lines : nil }

        let known = Set(code.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { trimmed(String($0)) })
        var left  = words.reduce(into: [:]) { $0[$1, default: 0] += 1 }
        var kept  = 0
        var found: NSRange?
        var place = lines.location
        while place < lines.upperBound {
            let line = text.lineRange(for: NSRange(location: place, length: 0))
            let own  = text.substring(with: line)
            let same = self.words(of: own).count { word in
                guard let count = left[word], count > 0 else { return false }

                left[word] = count - 1
                return true
            }
            kept += same
            if same > 0 || known.contains(trimmed(own)) { found = found?.union(line) ?? line }
            place = line.upperBound
        }
        return kept * 2 >= words.count ? found : nil
    }

    private static func words(of code: String) -> [Substring] {
        code.split { !($0.isLetter || $0.isNumber || $0 == "_") }
    }

    private static func trimmed(_ code: String) -> String { code.trimmingCharacters(in: .whitespacesAndNewlines) }
}
