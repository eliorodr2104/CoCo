#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Where a quote's card comes from")
struct QuoteOriginTests {

    @Test("From another corner all of it moves: the lines, the words, and what is taken off the page later")
    func movesTogether() throws {
        let glyphs = try #require(CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )?.makeImage())
        let line   = CGRect(x: 300, y: 120, width: 90, height: 17)
        let moved  = CGRect(x: 100, y: 70, width: 90, height: 17)
        var taken  : [Int] = []
        let origin = QuoteOrigin(
            lines  : [line],
            words  : [
                QuoteWord(text: "one", range: NSRange(location: 0, length: 3), frame: line),
                // Out of sight.
                QuoteWord(text: "two", range: NSRange(location: 4, length: 3)),
            ],
            extract: { places in
                taken = places
                return QuoteOrigin.Extract(rest: NSImage(), glyphs: glyphs, frame: line)
            }
        )
        let seen = origin.seen(from: CGPoint(x: 200, y: 50))
        #expect(seen.bounds == moved)
        #expect(seen.words.map(\.text) == ["one", "two"])
        #expect(seen.words[0].frame == moved)
        #expect(seen.words[1].frame.isNull)
        #expect(seen.extract([1])?.frame == moved)
        #expect(taken == [1])
    }
}
#endif
