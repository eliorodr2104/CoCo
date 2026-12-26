#if os(macOS)
import CoreGraphics
import Testing
@testable import CoCo

@MainActor
struct OnboardingWelcomeMetricsTests {

    @Test(
        "Every tile has its place, and each small one is centered under a large one",
        arguments: [
            CGSize(width: 680, height: 572),
            CGSize(width: 1200, height: 772),
            CGSize(width: 2560, height: 1400),
        ]
    )
    func tileFrames(window: CGSize) throws {
        let metrics = OnboardingWelcomeMetrics.fitting(window)
        let rows    = try [OnboardingViewModel.primaryProviders, OnboardingViewModel.secondaryProviders].map { row in
            try row.map { try #require(metrics.tileFrame(of: $0)) }
        }
        let (primary, secondary) = (rows[0], rows[1])
        #expect(OnboardingViewModel.allProviders.count == 8)

        for row in rows {
            #expect(row.count == 4)
            #expect(Set(row.map(\.minY)).count == 1)
            #expect(zip(row, row.dropFirst()).allSatisfy { $0.maxX < $1.minX })
        }
        #expect(primary.first?.minX == metrics.horizontalPadding)
        #expect(abs((primary.last?.maxX ?? 0) - metrics.horizontalPadding - metrics.span) < 0.001)
        #expect(zip(primary, secondary).allSatisfy { abs($0.midX - $1.midX) < 0.001 })

        // The horizon runs between them.
        #expect(primary.allSatisfy { $0.maxY < metrics.horizonOffset })
        #expect(secondary.allSatisfy { $0.minY > metrics.horizonOffset + metrics.horizonHeight })

        // Title, footer and their spacing take about 154 points.
        #expect(metrics.stageHeight + 154 < window.height)
        #expect(metrics.span + 2 * metrics.horizontalPadding <= window.width)
    }

    @Test("Tiles grow with the window, but only as far as its height allows")
    func growth() {
        let smallest = OnboardingWelcomeMetrics.fitting(CGSize(width: 680, height: 572))
        let large    = OnboardingWelcomeMetrics.fitting(CGSize(width: 1200, height: 772))
        let flat     = OnboardingWelcomeMetrics.fitting(CGSize(width: 1200, height: 572))

        #expect(smallest.primarySide == 108)
        #expect(large.primarySide > smallest.primarySide)
        #expect(flat.primarySide < large.primarySide)
        #expect(flat.stageHeight + 154 < 572)
    }
}
#endif
