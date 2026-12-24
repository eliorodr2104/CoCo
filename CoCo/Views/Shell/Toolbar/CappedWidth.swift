import SwiftUI

/// Offers its content no more than `width` and takes the room the content wants. A toolbar asks an item only for
/// its ideal size, and puts away what does not fit instead of making it shorter.
struct CappedWidth: Layout {

    let width: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache   : inout ()
    ) -> CGSize {
        subviews.first?.sizeThatFits(offer) ?? .zero
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal : ProposedViewSize,
        subviews : Subviews,
        cache    : inout ()
    ) {
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: offer)
    }

    private var offer: ProposedViewSize {
        ProposedViewSize(width: width, height: nil)
    }
}
