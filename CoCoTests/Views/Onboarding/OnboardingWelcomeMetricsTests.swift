#if os(macOS)
import CoreGraphics
import Testing
@testable import CoCo

@MainActor
struct OnboardingWelcomeMetricsTests {

    @Test(
        "Every tile has its place, and both rows share the same outer edges",
        arguments: [
            CGSize(width: 680, height: 572),
            CGSize(width: 1200, height: 772),
            CGSize(width: 2560, height: 1400),
        ]
    )
    func tileFrames(window: CGSize) throws {
        let metrics = OnboardingWelcomeMetrics.fitting(window)
        let frames = try OnboardingViewModel.allProviders.map { provider in
            try #require(metrics.tileFrame(of: provider))
        }
        let primary   = Array(frames.prefix(OnboardingViewModel.primaryProviders.count))
        let secondary = Array(frames.dropFirst(OnboardingViewModel.primaryProviders.count)
            .prefix(OnboardingViewModel.secondaryProviders.count))
        let api       = Array(frames.suffix(OnboardingViewModel.apiProviders.count))

        for row in [primary, api] {
            #expect(row.first?.minX == metrics.horizontalPadding)
            #expect(abs((row.last?.maxX ?? 0) - metrics.horizontalPadding - metrics.span) < 0.001)
            #expect(Set(row.map(\.minY)).count == 1)
            #expect(zip(row, row.dropFirst()).allSatisfy { $0.maxX < $1.minX })
        }
        // The centered 2-tile row sits symmetrically inside `span` matching the 4-tile API spacing.
        #expect(Set(secondary.map(\.minY)).count == 1)
        #expect(zip(secondary, secondary.dropFirst()).allSatisfy { $0.maxX < $1.minX })
        let leftMargin  = (secondary.first?.minX ?? 0) - metrics.horizontalPadding
        let rightMargin = metrics.horizontalPadding + metrics.span - (secondary.last?.maxX ?? 0)
        #expect(abs(leftMargin - rightMargin) < 0.001)

        // The horizon runs between the primary row and the two lower rows.
        #expect(primary.allSatisfy { $0.maxY < metrics.horizonOffset })
        #expect(secondary.allSatisfy { $0.minY > metrics.horizonOffset + metrics.horizonHeight })
        #expect(api.allSatisfy { $0.minY > (secondary.first?.maxY ?? 0) })
    }

    @Test("Tiles grow with the window, but only as far as its height allows")
    func growth() {
        let smallest = OnboardingWelcomeMetrics.fitting(CGSize(width: 680, height: 572))
        let large    = OnboardingWelcomeMetrics.fitting(CGSize(width: 1200, height: 772))
        let flat     = OnboardingWelcomeMetrics.fitting(CGSize(width: 1200, height: 572))

        #expect(smallest.primarySide == 96)
        #expect(large.primarySide > smallest.primarySide)
        #expect(flat.primarySide < large.primarySide)
        // Title, footer and their spacing take about 154 points.
        #expect(flat.stageHeight + 154 < 572)
    }
}
#endif
