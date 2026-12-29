import CoreGraphics
import Foundation

/// The words on their way between the page and a quote's card, each from its own place to its own place.
nonisolated struct QuoteLift: Identifiable, Sendable {

    struct Word: Equatable, Sendable {

        /// In the space the card is placed in, or null for one the page does not show.
        let page: CGRect
        /// In the space of the card.
        let card: CGRect
        /// Otherwise it goes where it was and comes where it will be, so it never runs over the others.
        var flies = true
        /// Which it is of the groups that leave one after the other.
        var group = 0
    }

    let id = UUID()
    let words     : [Word]
    /// The words as the page has them, and where that picture is in the same space.
    let pageGlyphs: CGImage
    let pageFrame : CGRect
    /// The words as the card has them. It starts where the card does.
    let cardGlyphs: CGImage
    let cardSize  : CGSize
    /// Pixels to a point, in both.
    let scale     : CGFloat

    /// Lets words that share a line both on the page and in the card go as one. Text that breaks elsewhere in
    /// the card has groups that would cross others to get there, and those do not fly.
    static func routed(_ words: [Word], to card: CGPoint) -> [Word] {
        var words  = words
        var groups: [Range<Int>] = []
        for index in words.indices where !words[index].page.isNull {
            if let last = groups.last, last.upperBound == index,
               abs(words[index].page.midY - words[index - 1].page.midY) < 2,
               abs(words[index].card.midY - words[index - 1].card.midY) < 2 {
                groups[groups.count - 1] = last.lowerBound ..< index + 1
            } else {
                groups.append(index ..< index + 1)
            }
        }
        for (group, range) in groups.enumerated() {
            for index in range { words[index].group = group }
        }

        // The start of the passage leads, then whoever has most to show.
        let order = groups.prefix(1) + groups.dropFirst().sorted { width(of: $0, in: words) > width(of: $1, in: words) }
        var flying: [Range<Int>] = []
        for range in order {
            let crosses = flying.contains { other in
                stride(from: 0.1, through: 0.9, by: 0.1).contains { way in
                    let shared = frame(of: range, in: words, to: card, way: way)
                        .intersection(frame(of: other, in: words, to: card, way: way))
                    // Lines may brush each other: they stand closer in the card.
                    return !shared.isNull && shared.height > 4 && shared.width > 1
                }
            }
            if crosses {
                for index in range { words[index].flies = false }
            } else {
                flying.append(range)
            }
        }
        for index in words.indices where words[index].page.isNull {
            words[index].flies = false
        }
        return words
    }

    private static func width(of range: Range<Int>, in words: [Word]) -> CGFloat {
        words[range].reduce(0) { $0 + $1.card.width }
    }

    private static func frame(
        of range: Range<Int>,
        in words: [Word],
        to card : CGPoint,
        way     : CGFloat
    ) -> CGRect {
        let from = words[range].reduce(CGRect.null) { $0.union($1.page) }
        let to   = words[range].reduce(CGRect.null) { $0.union($1.card) }.offsetBy(dx: card.x, dy: card.y)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * way }
        return CGRect(
            x     : mix(from.minX, to.minX),
            y     : mix(from.minY, to.minY),
            width : mix(from.width, to.width),
            height: mix(from.height, to.height)
        )
    }
}
