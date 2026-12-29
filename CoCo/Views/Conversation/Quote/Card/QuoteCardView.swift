#if os(macOS)
import SwiftUI

/// Shows a quote's card over the conversation. It goes over the composer, inside its `ComposerGlassContainer`,
/// so the card's glass and the composer's become one where they meet.
struct QuoteCardView: View {

    let model: QuoteCardModel
    /// The rows above the composer's field, from this view's corner. Read only with a card open: they move with every
    /// frame of a strip that rises.
    @Binding
    var shelf: CGRect

    /// The corner everything about the card is measured from, in global space: this view's side, which moves with its
    /// pane, at the top of the window, where a card stays as the composer grows.
    @State
    private var place = CardCorner()

    /// How far down the window this view is. It stays while the pane gets narrower.
    @State
    private var depth: CGFloat = 0

    @State
    private var anchor = NSView()

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .allowsHitTesting(false)

            if let card = model.card {
                QuoteCardSurface(
                    model: model,
                    card : card,
                    shelf: shelf.offsetBy(dx: 0, dy: depth),
                    top  : anchor.toolbarHeight,
                    space: place
                )
                .id(card.id)
                .transition(.identity)
                .offset(y: -depth)
            }
        }
        .background {
            WindowAnchor(view: anchor)
                .allowsHitTesting(false)
        }
        .task {
            // The first quote does not wait for the shader.
            await Task.detached(priority: .utility) { _ = QuoteLiftRenderer.shared }.value
        }
        .onGeometryChange(for: CGPoint.self) { proxy in
            proxy.frame(in: .global).origin
        } action: {
            place.corner = CGPoint(x: $0.x, y: 0)
            if depth != $0.y { depth = $0.y }
        }
    }
}
#endif
