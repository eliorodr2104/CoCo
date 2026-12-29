#if os(macOS)
import CoreText
import Foundation

/// The stretch of a rendered line that belongs to one glyph. The stretches of a line follow each
/// other without gaps and end on whole pixels, so drawn in place they add up to the line itself.
nonisolated struct MetalBlurTextGlyph: Equatable, Sendable {

    /// The same for the same glyph of the same font.
    let id  : Int
    /// Pixels from the line's leading edge.
    let minX: Int
    let maxX: Int

    var midX: Double { Double(minX + maxX) / 2 }

    /// Every glyph of `line` from left to right, over a texture `width` pixels wide.
    static func glyphs(
        of line: CTLine,
        scale  : CGFloat,
        width  : Int
    ) -> [MetalBlurTextGlyph] {
        var starts: [(id: Int, x: Int)] = []
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count      = CTRunGetGlyphCount(run)
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let fontID     = (attributes[kCTFontAttributeName] as? NSObject)?.hash ?? 0
            var ids        = [CGGlyph](repeating: 0, count: count)
            var positions  = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &ids)
            CTRunGetPositions(run, CFRange(), &positions)
            for (id, position) in zip(ids, positions) {
                starts.append((fontID &* 31 &+ Int(id), Int((position.x * scale).rounded())))
            }
        }
        starts.sort { $0.x < $1.x }

        var glyphs: [MetalBlurTextGlyph] = []
        for (index, start) in starts.enumerated() {
            let minX = index == 0 ? 0 : start.x
            let maxX = index + 1 < starts.count ? starts[index + 1].x : width
            // An accent shares its letter's place, and goes with it.
            guard maxX > minX, minX < width else { continue }
            glyphs.append(
                MetalBlurTextGlyph(
                    id  : start.id,
                    minX: minX,
                    maxX: min(maxX, width)
                )
            )
        }
        return glyphs
    }

    /// Glyphs that are in the same place in both lines: they have nothing to turn into.
    static func shared(
        _ old: [MetalBlurTextGlyph],
        _ new: [MetalBlurTextGlyph]
    ) -> Set<Int> {
        let places = Dictionary(old.map { ($0.minX, $0.id) }, uniquingKeysWith: { first, _ in first })
        return Set(new.filter { places[$0.minX] == $0.id }.map(\.minX))
    }
}
#endif
