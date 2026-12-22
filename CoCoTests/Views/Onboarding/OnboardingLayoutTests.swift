#if os(macOS)
import CoreGraphics
import Testing
@testable import CoCo

struct OnboardingLayoutTests {

    @Test("The column follows the window at every size and never comes closer to its edge than the margin")
    func columnIsFluid() {
        let widths  = stride(from: CGFloat(680), through: 1900, by: 20).map { $0 }
        let columns = widths.map(OnboardingLayout.contentWidth)

        #expect(zip(columns, columns.dropFirst()).allSatisfy { $0 < $1 })
        #expect(zip(widths, columns).allSatisfy { ($0 - $1) / 2 >= OnboardingLayout.minMargin })
        #expect(OnboardingLayout.contentWidth(in: 5000) == OnboardingLayout.maxContentWidth)
        #expect(OnboardingLayout.contentWidth(in: .infinity) == OnboardingLayout.maxContentWidth)
        #expect(OnboardingLayout.contentWidth(in: 0) == 0)
    }

    @Test("The back chevron hangs clear of the window's edge and of the title")
    func chevronHasRoom() {
        #expect(OnboardingLayout.minMargin + OnboardingLayout.chevronOffset >= 28)
        #expect(OnboardingLayout.chevronOffset + OnboardingLayout.chevronSize < 0)
    }
}
#endif
