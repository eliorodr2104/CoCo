import CoreGraphics
import Testing
@testable import CoCo

@Suite("Where the reader is as a row opens or closes")
struct ScrollAnchorTests {

    private func top(_ old: ClosedRange<CGFloat>, _ new: ClosedRange<CGFloat>, from top: CGFloat, isAtEnd: Bool = false) -> CGFloat? {
        func frame(_ range: ClosedRange<CGFloat>) -> CGRect {
            CGRect(x: 0, y: range.lowerBound, width: 100, height: range.upperBound - range.lowerBound)
        }
        return ScrollAnchor.visibleTop(toggling: frame(old), to: frame(new), from: top, isAtEnd: isAtEnd)
    }

    @Test("The row stays as far from the viewport's top")
    func stays() {
        #expect(top(500 ... 530, 500 ... 900, from: 400) == 400)
        #expect(top(500 ... 900, 500 ... 530, from: 400) == 400)
        // A short chat moves its rows up as it grows, and the viewport goes with them.
        #expect(top(500 ... 530, 450 ... 800, from: 400) == 350)
    }

    @Test("One closed from further down than it now is comes into view by its top")
    func closesFromFarDown() {
        #expect(top(500 ... 1500, 500 ... 530, from: 1200) == 500)
        #expect(top(500 ... 1500, 500 ... 530, from: 510) == 510)
    }

    @Test("One that is all above is not what is read")
    func above() {
        #expect(top(100 ... 200, 100 ... 130, from: 400) == nil)
    }

    @Test("At the end the end is kept, or the top of the row opened, whichever comes first")
    func end() {
        // The scroll view stops at the end, which is before this when the row fits.
        #expect(top(900 ... 930, 900 ... 1200, from: 400, isAtEnd: true) == 900)
        #expect(top(900 ... 1200, 900 ... 930, from: 700, isAtEnd: true) == .greatestFiniteMagnitude)
        // One that changes above the viewport takes no reader away from the end.
        #expect(top(100 ... 130, 100 ... 500, from: 400, isAtEnd: true) == .greatestFiniteMagnitude)
    }
}
