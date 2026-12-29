import CoreGraphics
import Testing
@testable import CoCo

@Suite("Where the files on the diff's glass are")
struct DiffFileLayoutTests {

    private let layout = DiffFileLayout(count: 20, rooms: [2: 300, 5: 100])

    @Test("Each file is under all of those before it and their lines")
    func tops() {
        #expect(layout.top(of: 0) == 0)
        #expect(layout.top(of: 2) == 80)
        #expect(layout.top(of: 3) == 420)
        #expect(layout.top(of: 5) == 500)
        #expect(layout.top(of: 6) == 640)
        #expect(layout.height == 20 * 40 + 400 + DiffFileLayout.foot)
    }

    @Test("The files in sight are found from where they are, lines and all")
    func filesInSight() {
        #expect(layout.files(from: 0, to: 10) == 0 ..< 1)
        // In the middle of the lines of the third.
        #expect(layout.files(from: 200, to: 300) == 2 ..< 3)
        #expect(layout.files(from: 419, to: 421) == 2 ..< 4)
        #expect(layout.files(from: 600, to: 700) == 5 ..< 8)
        // Past both ends, as a list that bounces is.
        #expect(layout.files(from: -80, to: 5000) == 0 ..< 20)
        #expect(layout.files(from: 5000, to: 5100) == 19 ..< 20)
        #expect(DiffFileLayout(count: 0).files(from: 0, to: 500).isEmpty)
    }

    @Test("Where a file is found again is where it is", arguments: 0 ..< 20)
    func agrees(index: Int) {
        let top = layout.top(of: index)
        #expect(layout.files(from: top, to: top + 1) == index ..< index + 1)
    }

    @Test("A file stays where it is as another one closes over it, or as near as the ends of the list let it")
    func offsets() {
        let closed = DiffFileLayout(count: 20)
        // The tenth, 200 under the top of what is seen.
        let start  = layout.top(of: 10) - 200
        let end    = closed.offset(with: 10, at: 200, in: 300)
        #expect(closed.top(of: 10) - end == 200)
        #expect(start - end == 400)
        #expect(closed.offset(with: 1, at: 200, in: 300) == 0)
        #expect(closed.offset(with: 19, at: 0, in: 300) == closed.height - 300)
        // Less than there is room for does not scroll.
        #expect(DiffFileLayout(count: 2).offset(with: 1, at: 0, in: 300) == 0)
    }
}
