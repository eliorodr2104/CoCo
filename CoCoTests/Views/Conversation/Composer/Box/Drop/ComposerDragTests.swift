import CoreGraphics
import Testing
@testable import CoCo

@Suite("Composer drag")
nonisolated struct ComposerDragTests {

    private let size  = CGSize(width: 600, height: 140)
    /// A box 100 high with 40 of strips and a panel on its left.
    private let shape = ComposerBodyShape(
        bulge   : ComposerBulge(left: 14, right: 214, height: 200, round: 20),
        shoulder: 40,
        rise    : 40
    )

    @Test("Only the outline takes a file: not the notch beside the shoulder nor the room beside a panel")
    func followsTheOutline() throws {
        func isOver(_ x: CGFloat, _ y: CGFloat) -> Bool {
            ComposerDrag(at: CGPoint(x: x, y: y), over: shape, in: size)?.isOver ?? false
        }
        #expect(isOver(300, 100))
        #expect(isOver(300, 20))
        #expect(isOver(100, -150))
        #expect(!isOver(594, 20))
        #expect(!isOver(400, -30))
    }

    @Test("A file lights the glass more the closer it comes, and not at all from afar")
    func growsCloser() throws {
        let near = try #require(ComposerDrag(at: CGPoint(x: 605, y: 100), over: shape, in: size))
        let far  = try #require(ComposerDrag(at: CGPoint(x: 630, y: 100), over: shape, in: size))
        #expect(!near.isOver)
        #expect(near.closeness > far.closeness)
        #expect(near.rise == 40)
        #expect(ComposerDrag(at: CGPoint(x: 640, y: 100), over: shape, in: size) == nil)
    }
}
