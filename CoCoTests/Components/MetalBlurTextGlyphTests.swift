#if os(macOS)
import AppKit
import CoreText
import Testing
@testable import CoCo

struct MetalBlurTextGlyphTests {

    private func glyphs(_ text: String) -> (glyphs: [MetalBlurTextGlyph], width: Int) {
        let attributed = NSAttributedString(
            string    : text,
            attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)]
        )
        let width = Int((attributed.size().width * 2).rounded(.up)) + 12
        return (
            MetalBlurTextGlyph.glyphs(
                of   : CTLineCreateWithAttributedString(attributed),
                scale: 2,
                width: width
            ),
            width
        )
    }

    @Test(
        "Glyphs cover the whole line without gaps, one for each character",
        arguments: ["Asks you", "Allowed", "MCP Servers · 3", "Città", "e\u{301}", "🚀 go"]
    )
    func coverage(text: String) {
        let (glyphs, width) = glyphs(text)
        #expect(glyphs.count == text.count)
        #expect(glyphs.first?.minX == 0)
        #expect(glyphs.last?.maxX == width)
        #expect(zip(glyphs, glyphs.dropFirst()).allSatisfy { $0.maxX == $1.minX })
        #expect(glyphs.allSatisfy { $0.maxX > $0.minX })
    }

    @Test("Only glyphs in the same place in both texts are shared")
    func shared() {
        let asks    = glyphs("Asks you").glyphs
        let allowed = glyphs("Allowed").glyphs
        #expect(MetalBlurTextGlyph.shared(asks, allowed) == [0])
        #expect(MetalBlurTextGlyph.shared(asks, asks).count == asks.count)
        #expect(MetalBlurTextGlyph.shared([], asks).isEmpty)
    }

    @Test("An empty text has no glyphs")
    func empty() {
        #expect(glyphs("").glyphs.isEmpty)
    }
}
#endif
