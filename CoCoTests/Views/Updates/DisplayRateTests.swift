#if os(macOS)
import Testing
@testable import CoCo

@Suite("The display's rate")
struct DisplayRateTests {

    @Test("A display is of the kind nearer to its rate", arguments: [(50, 60), (60, 60), (75, 60), (100, 120), (120, 120), (240, 120)])
    func tier(rate: Int, limit: Int) {
        #expect(DisplayRate(rate: rate, isApple: true).tier.rawValue == limit)
    }

    @Test("Only Apple's displays have Apple's names")
    func title() {
        #expect(DisplayRate(rate: 60, isApple: true).title == "Your display · Retina 60 Hz")
        #expect(DisplayRate(rate: 120, isApple: true).title == "Your display · ProMotion 120 Hz")
        #expect(DisplayRate(rate: 144, isApple: false).title == "Your display · 144 Hz")
    }
}
#endif
