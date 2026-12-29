import Foundation
import SwiftUI

/// The part of a passage in sight at the top of a quote's card, in the space of that band.
nonisolated struct QuotePassageLayout: Equatable, Sendable {

    let words: [QuoteWord]
    let size : CGSize

    init(words: [QuoteWord], size: CGSize) {
        self.words = words
        self.size  = size
    }

    /// Where the words of `text` came to stand in `layout`, which starts at `origin`.
    init(
        of text   : String,
        in layout : Text.Layout,
        at origin : CGPoint,
        size      : CGSize
    ) {
        var glyphs: [(offset: Int, line: Int, frame: CGRect)] = []
        // Characters are counted from the start of their paragraph, and an empty one has no glyphs.
        var paragraphs = Self.paragraphs(of: text)[...]
        var last       = -1
        let start      = layout.lazy.compactMap { $0.first?.first?.characterIndices.first }.first
        for (index, line) in layout.enumerated() {
            guard let start, line.typographicBounds.rect.minY + origin.y < size.height else { break }

            let marks = line.flatMap { run in
                run.compactMap { glyph in
                    glyph.characterIndices.min().map { (offset: start.distance(to: $0), frame: glyph.typographicBounds.rect) }
                }
            }
            guard let first = marks.map(\.offset).min(), let end = marks.map(\.offset).max() else { continue }

            if first <= last { paragraphs = paragraphs.dropFirst() }
            guard let paragraph = paragraphs.first else { break }

            last    = end
            glyphs += marks.map { ($0.offset + paragraph, index, $0.frame.offsetBy(dx: origin.x, dy: origin.y)) }
        }
        glyphs.sort { $0.offset < $1.offset }

        var next = 0
        words = QuoteWord.words(in: text).compactMap { word in
            while next < glyphs.count, glyphs[next].offset < word.range.location { next += 1 }
            guard next < glyphs.count, NSLocationInRange(glyphs[next].offset, word.range) else { return nil }

            // A word broken over two lines goes to where it starts.
            let line = glyphs[next].line
            var word = word
            while next < glyphs.count, NSLocationInRange(glyphs[next].offset, word.range) {
                if glyphs[next].line == line { word.frame = word.frame.union(glyphs[next].frame) }
                next += 1
            }
            return word
        }
        self.size = size
    }

    /// Where each paragraph with anything in it starts.
    private static func paragraphs(of text: String) -> [Int] {
        let whole  = text as NSString
        var starts: [Int] = []
        whole.enumerateSubstrings(
            in     : NSRange(location: 0, length: whole.length),
            options: [.byParagraphs, .substringNotRequired]
        ) { _, paragraph, _, _ in
            if paragraph.length > 0 { starts.append(paragraph.location) }
        }
        return starts
    }
}
