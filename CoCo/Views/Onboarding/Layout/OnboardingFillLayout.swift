#if os(macOS)
import SwiftUI

/// Gives its single child at least `minHeight`, or its natural height when that is taller. Cards
/// inside then share the whole stage in a large window and still scroll once they outgrow it.
nonisolated struct OnboardingFillLayout: Layout {

    let minHeight: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache   : inout ()
    ) -> CGSize {
        guard let child = subviews.first else { return .zero }

        let natural = child.sizeThatFits(
            ProposedViewSize(
                width : proposal.width,
                height: nil
            )
        )
        return CGSize(
            width : proposal.width ?? natural.width,
            height: max(natural.height, minHeight)
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal : ProposedViewSize,
        subviews : Subviews,
        cache    : inout ()
    ) {
        subviews.first?.place(
            at      : bounds.origin,
            proposal: ProposedViewSize(bounds.size)
        )
    }
}
#endif
