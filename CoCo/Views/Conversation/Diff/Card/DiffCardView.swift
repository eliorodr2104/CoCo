#if os(macOS)
import SwiftUI

/// Shows the changes over the conversation. It goes over the composer, inside its `ComposerGlassContainer`, as a
/// quote's card does.
struct DiffCardView: View {

    let model  : DiffCardModel
    let changes: GitChangesViewModel
    let pieces : PieceFlight
    /// The rows above the composer's field, from this view's corner.
    @Binding
    var shelf: CGRect

    /// This view's corner in global space, which the words the card comes from are in.
    @State
    private var place = CardCorner()

    /// How far down the window it is, which says how high the card can be. It stays while the pane gets narrower.
    @State
    private var depth: CGFloat = 0

    @State
    private var anchor = NSView()

    var body: some View {
        // Over it and not beside it: the window asks for the smallest size of all that is in it at every change, and the
        // card, whose place is worked out, would be laid out as narrow as it goes for the answer.
        Color.clear
            .allowsHitTesting(false)
            .overlay(alignment: .topLeading) {
                if let card = model.card {
                    DiffCardSurface(
                        model  : model,
                        card   : card,
                        changes: changes,
                        pieces : pieces,
                        shelf  : shelf,
                        top    : anchor.toolbarHeight - depth,
                        space  : place
                    )
                    .id(card.id)
                    .transition(.identity)
                }
            }
            .background {
                WindowAnchor(view: anchor)
                    .allowsHitTesting(false)
            }
            .onGeometryChange(for: CGPoint.self) { proxy in
                proxy.frame(in: .global).origin
            } action: {
                place.corner = $0
                if depth != $0.y { depth = $0.y }
            }
    }
}
#endif
