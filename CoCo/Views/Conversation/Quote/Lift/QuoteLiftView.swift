#if os(macOS)
import SwiftUI

/// Draws a `QuoteLift` part of the way.
///
/// SwiftUI's own animation says how far, in the same pass that moves the card's glass, and the words are
/// presented with that pass, so neither can be a frame behind the other. Nothing draws while nothing changes.
struct QuoteLiftView: View, Animatable {

    let lift    : QuoteLift?
    /// This view's corner, in the space the card is placed in.
    let corner  : CGPoint
    /// On the page at 0, in the card at 1.
    var progress: Double
    /// The card's corner, in the same space.
    var card    : CGPoint

    var animatableData: AnimatablePair<Double, CGPoint.AnimatableData> {
        get { AnimatablePair(progress, card.animatableData) }
        set {
            progress            = newValue.first
            card.animatableData = newValue.second
        }
    }

    var body: some View {
        Layer(lift: lift, corner: corner, progress: progress, card: card)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct Layer: NSViewRepresentable {

        let lift    : QuoteLift?
        let corner  : CGPoint
        let progress: Double
        let card    : CGPoint

        func makeNSView(context: Context) -> QuoteLiftLayerView {
            QuoteLiftLayerView()
        }

        func updateNSView(_ view: QuoteLiftLayerView, context: Context) {
            view.show(lift, from: corner, progress: progress, card: card)
        }

        func sizeThatFits(_ proposal: ProposedViewSize, nsView: QuoteLiftLayerView, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions()
        }
    }
}
#endif
