#if os(macOS)
import SwiftUI

/// Shows a quote's card over the conversation. It goes over the composer, inside its `ComposerGlassContainer`,
/// so the card's glass and the composer's become one where they meet.
struct QuoteCardView: View {

    let model: QuoteCardModel
    /// The rows above the composer's field, in global space. Read only with a card open: they move with every frame
    /// of a strip that rises.
    @Binding
    var shelf: CGRect

    /// This view's corner in global space, which everything about the card is in.
    @State
    private var corner: CGPoint = .zero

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
                    shelf: shelf,
                    top  : top
                )
                .id(card.id)
                .transition(.identity)
                .offset(x: -corner.x, y: -corner.y)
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
            corner = $0
        }
    }

    /// Under the window's toolbar.
    private var top: CGFloat {
        guard let window = anchor.window, let height = window.contentView?.bounds.height else { return 0 }

        return max(height - window.contentLayoutRect.maxY, 0)
    }
}
#endif
