import CoreGraphics
import Testing
@testable import CoCo

struct CoCoRadiiTests {

    @Test("Inner radius is the outer radius less the padding")
    func subtractsPadding() {
        #expect(CoCoRadii.concentric(outer: 16, padding: 6) == 10)
        #expect(CoCoRadii.concentric(outer: CoCoRadii.control, padding: 4) == 6)
        #expect(CoCoRadii.concentric(outer: 16, padding: 0) == 16)
    }

    @Test("Inner radius never drops below the minimum")
    func clampsToMinimum() {
        #expect(CoCoRadii.concentric(outer: 16, padding: 12) == 4)
        #expect(CoCoRadii.concentric(outer: 10, padding: 40) == 4)
        #expect(CoCoRadii.concentric(outer: 16, padding: 14, min: 6) == 6)
        #expect(CoCoRadii.concentric(outer: 10, padding: 20, min: 0) == 0)
    }
}
