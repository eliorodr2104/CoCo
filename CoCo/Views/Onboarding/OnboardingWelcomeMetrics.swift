#if os(macOS)
import CoreGraphics

/// Sizes of the welcome stage. The primary row (4), the horizon, and the API keys row (4) all
/// fill `span`, while the middle row (2) sits centered using the same column step as the API row,
/// and all of it grows with the window.
nonisolated struct OnboardingWelcomeMetrics: Equatable, Sendable {

    let span             : CGFloat
    let primarySide      : CGFloat
    let primaryIcon      : CGFloat
    let secondarySide    : CGFloat
    let secondaryIcon    : CGFloat
    let verticalPadding  : CGFloat

    let horizontalPadding: CGFloat = 32
    let labelSpacing     : CGFloat = 8
    let primaryLabel     : CGFloat = 15
    let secondaryLabel   : CGFloat = 13
    let horizonGap       : CGFloat = 12
    let horizonHeight    : CGFloat = 18
    let secondaryRowGap  : CGFloat = 16

    /// The sizes for a window, from those of the smallest one up. Tiles grow at about half the
    /// window's pace, and never past the height the title and the footer leave them.
    static func fitting(_ size: CGSize) -> OnboardingWelcomeMetrics {
        let minimumWidth: CGFloat = 680
        // Labels, gaps, title and footer, with some air around them, and the three rows at scale `1`.
        let fixedHeight : CGFloat = 330
        let tilesHeight : CGFloat = 216

        let byWidth  = 1 + (size.width / minimumWidth - 1) * 0.55
        let byHeight = (size.height - fixedHeight) / tilesHeight
        let scale    = min(max(min(byWidth, byHeight), 1), 1.8)

        return OnboardingWelcomeMetrics(
            span           : (456 * scale).rounded(),
            primarySide    : (96 * scale).rounded(),
            primaryIcon    : (52 * scale).rounded(),
            secondarySide  : (60 * scale).rounded(),
            secondaryIcon  : (30 * scale).rounded(),
            verticalPadding: 14
        )
    }

    var primaryTop: CGFloat { verticalPadding }

    /// Distance from the stage's top edge to the crest of the horizon.
    var horizonOffset: CGFloat {
        primaryTop + primarySide + labelSpacing + primaryLabel + horizonGap
    }

    var secondaryTop: CGFloat {
        horizonOffset + horizonHeight + horizonGap
    }

    var apiTop: CGFloat {
        secondaryTop + secondarySide + labelSpacing + secondaryLabel + secondaryRowGap
    }

    var stageHeight: CGFloat {
        apiTop + secondarySide + labelSpacing + secondaryLabel + verticalPadding
    }

    func spacing(
        side : CGFloat,
        count: Int
    ) -> CGFloat {
        guard count > 1 else { return 0 }
        return (span - side * CGFloat(count)) / CGFloat(count - 1)
    }

    /// Horizontal spacing matching the 4-tile external API row so the 2-tile row sits cleanly
    /// aligned beneath the middle pair.
    @MainActor
    var secondaryPairSpacing: CGFloat {
        spacing(side: secondarySide, count: max(2, OnboardingViewModel.apiProviders.count))
    }

    /// Where a provider's tile sits inside the stage, for what is drawn around it.
    @MainActor
    func tileFrame(of provider: ModelProvider) -> CGRect? {
        let rows: [([ModelProvider], CGFloat, CGFloat, CGFloat)] = [
            (OnboardingViewModel.primaryProviders, primarySide, primaryTop, spacing(side: primarySide, count: OnboardingViewModel.primaryProviders.count)),
            (OnboardingViewModel.secondaryProviders, secondarySide, secondaryTop, secondaryPairSpacing),
            (OnboardingViewModel.apiProviders, secondarySide, apiTop, spacing(side: secondarySide, count: OnboardingViewModel.apiProviders.count)),
        ]
        for (providers, side, top, gap) in rows {
            guard let index = providers.firstIndex(of: provider) else { continue }

            let rowWidth = side * CGFloat(providers.count) + gap * CGFloat(max(0, providers.count - 1))
            let startX   = horizontalPadding + (span - rowWidth) / 2
            let step     = side + gap
            return CGRect(
                x     : startX + CGFloat(index) * step,
                y     : top,
                width : side,
                height: side
            )
        }
        return nil
    }
}
#endif
