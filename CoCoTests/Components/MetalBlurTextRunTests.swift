#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Runs of a Metal label")
struct MetalBlurTextRunTests {

    private let font = NSFont.systemFont(ofSize: 12.5)

    private func run(_ text: String, gap: CGFloat = 0) -> MetalBlurTextRun {
        MetalBlurTextRun(text: text, font: font, color: .primary, gap: gap)
    }

    private func width(_ texts: [String]) -> CGFloat {
        texts.reduce(0) { $0 + ($1 as NSString).size(withAttributes: [.font: font]).width }
    }

    @Test("Long runs share what the short ones leave, and end in an ellipsis")
    func sharesTheWidth() {
        let long  = String(repeating: "many words ", count: 20)
        let texts = MetalBlurTextRun.texts(of: [run("CoCo"), run(long, gap: 7), run("|", gap: 7), run(long, gap: 7)], in: 400)
        #expect(texts[0] == "CoCo")
        #expect(texts[2] == "|")
        #expect(texts[1].hasSuffix("\u{2026}"))
        #expect(texts[1] == texts[3])
        #expect(width(texts) + 21 <= 400)
        #expect(width(texts) + 21 > 330)

        // A short note is whole, and the passage has the rest.
        let noted = MetalBlurTextRun.texts(of: [run("CoCo"), run(long, gap: 7), run("why?", gap: 7)], in: 400)
        #expect(noted[2] == "why?")
        #expect(noted[1].count > texts[1].count)
    }

    @Test("What fits is left alone, and no width at all is no crash")
    func handlesTheEnds() {
        #expect(MetalBlurTextRun.texts(of: [run("a"), run("b")], in: 400) == ["a", "b"])
        #expect(MetalBlurTextRun.texts(of: [run("words"), run("\u{1F469}\u{200D}\u{1F4BB} words")], in: 0) == ["\u{2026}", "\u{2026}"])
        #expect(MetalBlurTextRun.texts(of: [], in: 10).isEmpty)
    }
}
#endif
