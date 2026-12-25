#if os(macOS)
import Testing
@testable import CoCo

@Suite("The display's rate")
struct DisplayRateTests {

    @Test("A display is of the kind nearer to its rate", arguments: [(50, 60), (60, 60), (75, 60), (100, 120), (120, 120), (240, 120)])
    func tier(rate: Int, limit: Int) {
        #expect(DisplayRate(rate: rate).tier.rawValue == limit)
    }
}
#endif
