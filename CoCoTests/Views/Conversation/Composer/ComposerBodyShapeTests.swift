import CoreGraphics
import SwiftUI
import Testing
@testable import CoCo

@Suite("Composer body shape")
nonisolated struct ComposerBodyShapeTests {

    private let box = CGRect(x: 0, y: 0, width: 600, height: 84)

    /// The box with a shoulder of `height` on it.
    private func body(shoulder height: CGFloat) -> CGRect {
        CGRect(x: 0, y: -height, width: 600, height: 84 + height)
    }

    @Test("At rest it is the box alone, with round corners")
    func restsAsTheBox() {
        let path = ComposerBodyShape().path(in: box)
        #expect(path.boundingRect == box)
        #expect(!path.contains(CGPoint(x: 2, y: 2)))
        #expect(path.contains(CGPoint(x: 21, y: 1)))
    }

    @Test("A panel near a side stands level with it, and otherwise keeps room for its fillets")
    func placesPanels() {
        let models = ComposerBulge.panel(CGSize(width: 336, height: 300), at: 500, in: 600)
        #expect(models.left == 264 && models.right == 600)
        let projects = ComposerBulge.panel(CGSize(width: 240, height: 100), at: 140, in: 600)
        #expect(projects.left == 0 && projects.right == 240)
        let middle = ComposerBulge.panel(CGSize(width: 240, height: 100), at: 300, in: 600)
        #expect(middle.left == 180)
        // A narrow window gives the whole width and no more.
        let narrow = ComposerBulge.panel(CGSize(width: 336, height: 300), at: 200, in: 300)
        #expect(narrow.left == 0 && narrow.right == 300)
    }

    @Test("A panel is one outline with the box: concave where they meet, straight where they are level")
    func joinsThePanel() {
        let bulge = ComposerBulge.panel(CGSize(width: 336, height: 300), at: 500, in: 600)
        let path  = ComposerBodyShape(bulge: bulge).path(in: box)
        #expect(abs(path.boundingRect.minY + 300) < 0.01)
        #expect(path.boundingRect.width == 600)
        // The fillet fills the inner corner; past it, there is nothing over the box.
        #expect(path.contains(CGPoint(x: 262, y: -2)))
        #expect(!path.contains(CGPoint(x: 246, y: -2)))
        // The box's own corner is gone where the panel is level with its side.
        #expect(path.contains(CGPoint(x: 599, y: 1)))
    }

    @Test("Every pose on the way stays on the box, above its bottom and inside its sides", arguments: 0...40)
    func staysWhole(step: Int) {
        let progress = CGFloat(step) / 40
        let models   = ComposerBulge.panel(CGSize(width: 336, height: 300), at: 520, in: 600)
        let projects = ComposerBulge.panel(CGSize(width: 240, height: 100), at: 92, in: 600)
        for (start, end) in [
            (ComposerBulge.rest(at: 520), models),
            (.swelling(at: 92), projects),
            (models, projects),
        ] {
            for shoulder: CGFloat in [0, 3, 14, 49, 147] {
                let bulge = ComposerBulge(
                    left  : start.left + (end.left - start.left) * progress,
                    right : start.right + (end.right - start.right) * progress,
                    height: start.height + (end.height - start.height) * progress,
                    round : start.round + (end.round - start.round) * progress
                )
                let bounds = ComposerBodyShape(bulge: bulge, shoulder: shoulder, rise: shoulder)
                    .path(in: body(shoulder: shoulder))
                    .boundingRect
                #expect(bounds.minX >= -0.01 && bounds.maxX <= 600.01)
                #expect(abs(bounds.maxY - 84) < 0.01)
                #expect(bounds.minY >= -shoulder - max(bulge.height, 0) - 0.01)
                #expect(bounds.minY.isFinite)
            }
        }
    }

    @Test("The shoulder stands 14 points in on each side and leaves the box's corners alone")
    func raisesTheShoulder() {
        let path = ComposerBodyShape(shoulder: 98, rise: 98).path(in: body(shoulder: 98))
        #expect(path.contains(CGPoint(x: 15, y: -30)))
        #expect(!path.contains(CGPoint(x: 13, y: -30)))
        #expect(!path.contains(CGPoint(x: 2, y: 2)))
    }

    @Test("The arrow keys go around the project list, folder chooser included")
    func movesThroughProjects() {
        #expect(ComposerProjectPopover.row(after: nil, step: 1, through: 2) == 0)
        #expect(ComposerProjectPopover.row(after: nil, step: -1, through: 2) == 2)
        #expect(ComposerProjectPopover.row(after: 2, step: 1, through: 2) == 0)
        #expect(ComposerProjectPopover.row(after: 0, step: -1, through: 2) == 2)
        #expect(ComposerProjectPopover.row(after: nil, step: 1, through: 0) == 0)
    }

    @Test("The shoulder rises and sinks on a box that stays where it is")
    func risesOnTheBox() {
        // Its room is there before it is, and gone before it is.
        for (room, rise) in [(58, 0), (58, 20), (58, 58), (0, 58), (0, 20)] as [(CGFloat, CGFloat)] {
            let bounds = ComposerBodyShape(shoulder: room, rise: rise).path(in: body(shoulder: room)).boundingRect
            #expect(abs(bounds.minY + rise) < 0.01)
            #expect(abs(bounds.maxY - 84) < 0.01)
        }
    }
}
