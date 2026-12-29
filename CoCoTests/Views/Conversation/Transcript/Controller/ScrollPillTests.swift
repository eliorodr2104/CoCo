#if os(macOS)
import CoreGraphics
import Testing
@testable import CoCo

struct ScrollPillTests {

    @Test("The way back to the end shows past 120 points and stays until the reader is within 40")
    func hysteresis() {
        var isAway = false
        let seen = [0, 100, 120, 121, 80, 119, 40, 39, 41, 120, 130].map { (distance: CGFloat) in
            isAway = TranscriptController.isAway(at: distance, wasAway: isAway)
            return isAway
        }
        #expect(seen == [false, false, false, true, true, true, true, false, false, false, true])
    }
}
#endif
