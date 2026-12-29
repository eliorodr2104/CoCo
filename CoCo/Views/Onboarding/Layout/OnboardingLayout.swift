#if os(macOS)
import SwiftUI

/// The single grid every onboarding stage sits on: titles, cards, the stage indicator and the
/// primary button share one edge, and text inside a card shares a second one.
nonisolated enum OnboardingLayout {

    /// Smallest edge of titles, cards and footer content. The back chevron hangs in this margin, and
    /// still stands clear of the window's edge.
    static let minMargin      : CGFloat = 72
    /// Share of the window each margin takes once that is more than `minMargin`.
    static let marginRatio    : CGFloat = 0.08
    /// Inset of row text inside a card.
    static let cardInset      : CGFloat = 16
    /// Only reached on very large displays, where a longer row would be hard to follow.
    static let maxContentWidth: CGFloat = 1600
    static let wideThreshold  : CGFloat = 900
    /// Tallest the cards of a stage grow; beyond it, stage and title are centered.
    static let maxContentHeight: CGFloat = 760
    /// Content height from which stages show their fuller form.
    static let roomyThreshold : CGFloat = 540

    /// Measured from the titlebar's safe area, not from the top of the window.
    static let headerTop      : CGFloat = 20
    static let headerSpacing  : CGFloat = 28
    static let sectionSpacing : CGFloat = 24
    static let footerHeight   : CGFloat = 64
    static let chevronSize    : CGFloat = 34
    /// Leaves `8pt` between the chevron's hit area and the title.
    static let chevronOffset  : CGFloat = -42

    /// Width of the shared column in a window of `width`: it follows the window at every size.
    static func contentWidth(in width: CGFloat) -> CGFloat {
        guard width.isFinite else { return maxContentWidth }
        let margin = max(minMargin, width * marginRatio)
        return min(max(width - 2 * margin, 0), maxContentWidth)
    }

    static func isWide(_ width: CGFloat) -> Bool {
        width >= wideThreshold
    }

    static func isRoomy(_ height: CGFloat) -> Bool {
        height >= roomyThreshold
    }
}

extension View {

    /// Places content on the shared onboarding column, which widens with the window.
    func onboardingColumn(alignment: Alignment = .leading) -> some View {
        OnboardingColumnLayout {
            frame(
                maxWidth : .infinity,
                alignment: alignment
            )
        }
    }
}
#endif
