#if os(macOS)
import CoreGraphics

/// Sizes of the welcome stage: two rows of four in the same columns, with the horizon between them. The large row and
/// the horizon fill `span`, each small tile is centered under a large one, and all of it grows with the window.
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

    /// The sizes for a window, from those of the smallest one up. Tiles grow at about half the
    /// window's pace, and never past the height the title and the footer leave them.
    static func fitting(_ size: CGSize) -> OnboardingWelcomeMetrics {
        let minimumWidth: CGFloat = 680
        // Labels, gaps, title and footer, with some air around them, and the two rows at scale `1`.
        let fixedHeight : CGFloat = 336
        let tilesHeight : CGFloat = 176

        let byWidth  = 1 + (size.width / minimumWidth - 1) * 0.55
        let byHeight = (size.height - fixedHeight) / tilesHeight
        let scale    = min(max(min(byWidth, byHeight), 1), 1.8)

        return OnboardingWelcomeMetrics(
            span           : (516 * scale).rounded(),
            primarySide    : (108 * scale).rounded(),
            primaryIcon    : (58 * scale).rounded(),
            secondarySide  : (68 * scale).rounded(),
            secondaryIcon  : (34 * scale).rounded(),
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

    var stageHeight: CGFloat {
        secondaryTop + secondarySide + labelSpacing + secondaryLabel + verticalPadding
    }

    /// From the center of one column to that of the next.
    @MainActor
    private var columnStep: CGFloat {
        (span - primarySide) / CGFloat(OnboardingViewModel.primaryProviders.count - 1)
    }

    /// Between tiles of `side`, for them to be centered in their columns.
    @MainActor
    func spacing(side: CGFloat) -> CGFloat {
        columnStep - side
    }

    /// Where a provider's tile sits inside the stage, for what is drawn around it.
    @MainActor
    func tileFrame(of provider: ModelProvider) -> CGRect? {
        let rows = [
            (OnboardingViewModel.primaryProviders, primarySide, primaryTop),
            (OnboardingViewModel.secondaryProviders, secondarySide, secondaryTop),
        ]
        for (providers, side, top) in rows {
            guard let column = providers.firstIndex(of: provider) else { continue }

            return CGRect(
                x     : horizontalPadding + (primarySide - side) / 2 + CGFloat(column) * columnStep,
                y     : top,
                width : side,
                height: side
            )
        }
        return nil
    }
}
#endif
