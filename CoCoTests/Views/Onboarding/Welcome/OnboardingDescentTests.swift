#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct OnboardingDescentTests {

    private let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test("The line waits above the window, comes down without turning back, and stops at its place")
    func linePosition() {
        let above = -(300 + OnboardingDescent.margin)
        #expect(OnboardingDescent(start: nil, height: 300).offset(at: start) == above)

        let descent = OnboardingDescent(start: start, height: 300)
        let offsets = stride(from: 0, through: OnboardingDescent.duration, by: 0.05).map {
            descent.offset(at: start.addingTimeInterval($0))
        }
        #expect(abs((offsets.first ?? 0) - above) < 0.01)
        #expect(zip(offsets, offsets.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(abs(descent.offset(at: start.addingTimeInterval(10))) < 0.01)
    }

    @Test("Content is dark until the line enters its range and fully lit once it leaves it")
    func exposure() {
        #expect(OnboardingDescent.exposure(over: -56 ... -6, offset: -60) == 0)
        #expect(OnboardingDescent.exposure(over: -56 ... -6, offset: -31) == 0.5)
        #expect(OnboardingDescent.exposure(over: -56 ... -6, offset: 0) == 1)
    }
}
#endif
