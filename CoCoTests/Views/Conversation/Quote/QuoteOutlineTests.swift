import SwiftUI
import Testing
@testable import CoCo

@Suite("Quote outline")
nonisolated struct QuoteOutlineTests {

    private let card = QuoteOutline(CGRect(x: 100, y: 50, width: 400, height: 200), radius: 20)

    private func mix(_ from: QuoteOutline, _ to: QuoteOutline, _ share: Double) -> QuoteOutline {
        var step = to - from
        step.scale(by: share)
        return from + step
    }

    @Test("One line is its own rectangle")
    func wrapsOneLine() {
        let line = CGRect(x: 10, y: 20, width: 90, height: 17)
        #expect(QuoteOutline(selection: [line]).bounds == line)
    }

    @Test("Several lines make a staircase that never shows past them")
    func stepsInsideLines() {
        let lines = [
            CGRect(x: 60, y: 0, width: 140, height: 20),
            CGRect(x: 0, y: 20, width: 180, height: 20),
            CGRect(x: 0, y: 40, width: 200, height: 20),
            CGRect(x: 0, y: 60, width: 50, height: 20),
            // Another paragraph.
            CGRect(x: 0, y: 88, width: 70, height: 20),
        ]
        let path = QuoteOutline(selection: lines).path
        for line in lines.dropLast() {
            #expect(path.contains(CGPoint(x: line.midX, y: line.midY)))
        }
        for x in stride(from: 0.5, to: 220, by: 3) {
            for y in stride(from: 0.5, to: 120, by: 1) where path.contains(CGPoint(x: x, y: y)) {
                // Inner corners are soft too, by less than a point.
                #expect(lines.contains { $0.insetBy(dx: -1, dy: -1).contains(CGPoint(x: x, y: y)) })
            }
        }
        // Lines with nothing in common, as short and indented code has.
        let far = [
            CGRect(x: 0, y: 0, width: 90, height: 20), CGRect(x: 60, y: 20, width: 40, height: 20),
            CGRect(x: 0, y: 40, width: 20, height: 20), CGRect(x: 0, y: 60, width: 30, height: 20),
        ]
        #expect(QuoteOutline(selection: far).bounds == far[0])
        #expect(QuoteOutline(selection: []) == .zero)
    }

    @Test("Two lines that do not even touch still make one outline")
    func joinsTwoLines() {
        let outline = QuoteOutline(selection: [
            CGRect(x: 300, y: 0, width: 100, height: 20), CGRect(x: 0, y: 20, width: 60, height: 20),
        ])
        #expect(outline.bounds == CGRect(x: 0, y: 0, width: 400, height: 40))
        #expect(outline.path.contains(CGPoint(x: 350, y: 10)))
        #expect(outline.path.contains(CGPoint(x: 30, y: 30)))
        #expect(!outline.path.contains(CGPoint(x: 350, y: 30)))
    }

    @Test("Each end is exact and every frame between them stays between them")
    func opensIntoTheCard() {
        let start = QuoteOutline(selection: [
            CGRect(x: 260, y: 100, width: 140, height: 20), CGRect(x: 120, y: 120, width: 280, height: 20),
            CGRect(x: 120, y: 140, width: 60, height: 20),
        ])
        #expect(mix(start, card, 0) == start)
        #expect(mix(start, card, 1).bounds == card.bounds)
        for step in 1 ..< 20 {
            let bounds = mix(start, card, Double(step) / 20).path.boundingRect
            #expect(card.bounds.insetBy(dx: -0.01, dy: -0.01).contains(bounds))
            #expect(bounds.insetBy(dx: -0.01, dy: -0.01).contains(start.bounds))
        }
        // Past the end, as a spring goes, and with nothing to draw.
        #expect(!mix(start, card, 1.05).path.isEmpty)
        #expect(QuoteOutline.zero.path.isEmpty)
    }

    @Test("A card is a rounded rectangle: its corners are cut and its sides are straight")
    func roundsTheCard() {
        let path = card.path
        #expect(path.boundingRect == card.bounds)
        #expect(!path.contains(CGPoint(x: 102, y: 52)))
        #expect(path.contains(CGPoint(x: 101, y: 150)))
        #expect(path.contains(CGPoint(x: 499, y: 117)))
    }

    @Test("The light runs from the top right corner, around the same card its glass is drawn as")
    func tracesFromTheCorner() throws {
        let rect   = CGRect(x: 0, y: 0, width: 600, height: 300)
        let traced = QuoteCardShape(outline: card, isTraced: true).path(in: rect)
        // Where the rounding of that corner begins, on the top edge.
        let start  = try #require(traced.trimmedPath(from: 0, to: 0.001).currentPoint)
        #expect(abs(start.y - card.bounds.minY) < 0.5)
        #expect(card.bounds.maxX - start.x < 30)
        #expect(traced.boundingRect == QuoteCardShape(outline: card).path(in: rect).boundingRect)

        // On its way it is still the light's, and not the glass's.
        var shape = QuoteCardShape(outline: card, isTraced: true)
        shape.animatableData = card.offset(by: CGPoint(x: 10, y: 0))
        #expect(shape.path(in: rect) == card.offset(by: CGPoint(x: 10, y: 0)).traced)
    }
}
