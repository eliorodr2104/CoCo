#if os(macOS)
import SwiftUI

/// A request's card in a view that is used again for others: each request has a card of its own, so what was
/// chosen in one, or that it was just answered, says nothing of the next.
struct InteractionCard: View {

    let bubble: AgentInteractionBubbleView

    var body: some View {
        bubble.id(bubble.interaction.id)
    }
}
#endif
