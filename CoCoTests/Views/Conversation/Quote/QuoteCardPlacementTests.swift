import CoreGraphics
import Testing
@testable import CoCo

@Suite("Quote card placement")
nonisolated struct QuoteCardPlacementTests {

    private let composer = CGRect(x: 100, y: 500, width: 600, height: 0)
    private var area: CGRect { QuoteCardPlacement.area(above: composer, top: 50) }
    private let size = CGSize(width: 440, height: 220)

    @Test("The words open where they were selected")
    func opensOverTheWords() {
        let line = CGRect(x: 300, y: 200, width: 200, height: 20)
        let card = QuoteCardPlacement.frame(of: size, over: line, in: area)
        #expect(card.midX == line.midX)
        #expect(card.minY == line.minY - QuoteCardPlacement.headHeight)
    }

    @Test("Near an edge it stays inside the column and clear of the composer")
    func staysInside() {
        for line in [CGRect(x: 100, y: 52, width: 30, height: 20), CGRect(x: 690, y: 490, width: 10, height: 20)] {
            let card = QuoteCardPlacement.frame(of: size, over: line, in: area)
            #expect(area.contains(card))
            #expect(card.maxY <= composer.minY - QuoteCardPlacement.gap)
        }
        #expect(QuoteCardPlacement.frame(of: size, over: nil, in: area).maxY == area.maxY)
    }

    @Test("Growing, it stays put until it meets the composer")
    func growsInPlace() {
        let card  = QuoteCardPlacement.frame(of: size, over: CGRect(x: 300, y: 240, width: 9, height: 9), in: area)
        let taller = QuoteCardPlacement.frame(of: CGSize(width: 440, height: 240), over: nil, keeping: card, in: area)
        #expect(taller.origin == card.origin)
        let tallest = QuoteCardPlacement.frame(of: CGSize(width: 440, height: 300), over: nil, keeping: card, in: area)
        #expect(tallest.maxY == area.maxY)
    }

    @Test("With too little room its head stays in sight")
    func keepsTheHead() {
        let low = QuoteCardPlacement.area(above: CGRect(x: 0, y: 200, width: 300, height: 36), top: 50)
        let card = QuoteCardPlacement.frame(of: size, over: nil, in: low)
        #expect(card.minY == low.minY)
        #expect(card.width == 300)
        #expect(QuoteCardPlacement.width(in: low) == 300)
    }
}
