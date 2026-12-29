import CoreGraphics
import Foundation

/// A word of a quoted passage with the punctuation beside it, and where it stands on screen.
nonisolated struct QuoteWord: Hashable, Sendable {

    let text : String
    /// Its characters in the text it is a word of.
    let range: NSRange
    /// From its ascenders to its descenders, or null while it is out of sight.
    var frame: CGRect = .null

    /// Far more words than a card shows at once.
    private static let limit = 240

    /// The first words of `text`, as any language parts them, none of them placed yet.
    static func words(in text: String) -> [QuoteWord] {
        let whole = text as NSString
        var words: [QuoteWord] = []
        whole.enumerateSubstrings(
            in     : NSRange(location: 0, length: whole.length),
            options: [.byWords, .substringNotRequired]
        ) { _, _, enclosing, stop in
            let blank = CharacterSet.whitespacesAndNewlines
            let first = whole.rangeOfCharacter(from: blank.inverted, range: enclosing)
            let last  = whole.rangeOfCharacter(from: blank.inverted, options: .backwards, range: enclosing)
            guard first.location != NSNotFound else { return }

            let range = NSUnionRange(first, last)
            words.append(QuoteWord(text: whole.substring(with: range), range: range))
            stop.pointee = ObjCBool(words.count == limit)
        }
        return words
    }

    /// Which word of `source` each word of `target` is. The two say the same but for marks that only one of
    /// them has, as a passage in Markdown does, so a word is looked for a little further on and never back.
    static func pairs(
        from source: [QuoteWord],
        to target  : [QuoteWord]
    ) -> [(source: Int, target: Int)] {
        let source = source.map { letters(of: $0.text) }
        var next   = 0
        return target.enumerated().compactMap { index, word in
            let letters = letters(of: word.text)
            let ahead   = next ..< min(next + 8, source.count)
            guard !letters.isEmpty, let found = ahead.first(where: { source[$0] == letters }) else { return nil }

            next = found + 1
            return (found, index)
        }
    }

    private static func letters(of text: String) -> String {
        String(text.unicodeScalars.filter(CharacterSet.alphanumerics.contains))
    }
}
