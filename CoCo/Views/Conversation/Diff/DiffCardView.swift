#if os(macOS)
import SwiftUI

/// Shows the changes over the conversation. It goes over the composer, inside its `ComposerGlassContainer`, as a
/// quote's card does.
struct DiffCardView: View {

    let model  : DiffCardModel
    let changes: GitChangesViewModel
    let pieces : PieceFlight
    /// The rows above the composer's field, in global space.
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
                DiffCardSurface(
                    model  : model,
                    card   : card,
                    changes: changes,
                    pieces : pieces,
                    shelf  : shelf,
                    top    : anchor.toolbarHeight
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
        .onGeometryChange(for: CGPoint.self) { proxy in
            proxy.frame(in: .global).origin
        } action: {
            corner = $0
        }
    }
}
#endif
