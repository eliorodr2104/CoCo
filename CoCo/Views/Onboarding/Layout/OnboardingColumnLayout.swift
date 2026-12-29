#if os(macOS)
import SwiftUI

/// Centers its single child in the width it is offered, as wide as `OnboardingLayout` allows there.
/// A layout rather than a measured width, so a resize is followed in the same frame.
nonisolated struct OnboardingColumnLayout: Layout {

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache   : inout ()
    ) -> CGSize {
        guard let child = subviews.first else { return .zero }

        let size = child.sizeThatFits(
            ProposedViewSize(
                width : proposal.width.map(OnboardingLayout.contentWidth),
                height: proposal.height
            )
        )
        return CGSize(
            width : proposal.width ?? size.width + 2 * OnboardingLayout.minMargin,
            height: size.height
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal : ProposedViewSize,
        subviews : Subviews,
        cache    : inout ()
    ) {
        subviews.first?.place(
            at      : CGPoint(x: bounds.midX, y: bounds.minY),
            anchor  : .top,
            proposal: ProposedViewSize(
                width : OnboardingLayout.contentWidth(in: bounds.width),
                height: bounds.height
            )
        )
    }
}
#endif
