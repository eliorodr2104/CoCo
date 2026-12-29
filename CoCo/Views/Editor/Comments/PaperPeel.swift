#if os(macOS)
import SwiftUI

/// A card that comes off the text as a sheet of paper does: it unfolds from its upper edge and is lifted, then lies flat
/// where it belongs, without a shadow.
///
/// It takes the same room all along. At 1 it leaves the card as it is.
struct PaperPeel: ViewModifier, Animatable {

    static let motion = Animation.smooth(duration: 0.34)

    /// Of the card, what is unfolded from the start.
    private static let fold : CGFloat = 0.2
    /// What shines around a card goes a little past it.
    private static let reach: CGFloat = 40

    /// How much of the way it has come, from 0 to 1.
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// Of the height, how much is unfolded.
    var reveal : CGFloat { Self.fold + (1 - Self.fold) * progress }
    /// How far above its place it is.
    var rise   : CGFloat { 6 * lift }
    var scale  : CGFloat { 1 - 0.03 * lift }
    /// Below it: over it there is a line of text right away.
    var shadow : (opacity: Double, radius: CGFloat, y: CGFloat) { (0.3 * lift, 10 * lift, 10 * lift) }

    private var lift: Double { max(1 - progress, 0) }

    func body(content: Content) -> some View {
        content
            .clipShape(Rectangle().inset(by: -Self.reach).scale(x: 1, y: reveal, anchor: .top))
            .shadow(color: .black.opacity(shadow.opacity), radius: shadow.radius, y: shadow.y)
            .scaleEffect(scale, anchor: .top)
            .offset(y: -rise)
    }
}
#endif
