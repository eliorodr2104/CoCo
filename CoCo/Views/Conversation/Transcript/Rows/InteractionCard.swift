#if os(macOS)
import SwiftUI

/// A request's card in a view that is used again for others: each request has a card of its own, so what was
/// chosen in one, or that it was just answered, says nothing of the next.
struct InteractionCard: View {

    let bubble : AgentInteractionBubbleView
    var isAtEnd = false

    var body: some View {
        bubble.id(bubble.interaction.id)
            .keepsToRow(isAtEnd: isAtEnd)
    }
}

extension View {

    /// While an edge is dragged a card has another width before its row has the height for it. Until then it keeps to the
    /// edge of the row that does not move with that height: its top, or its bottom at the chat's end.
    func keepsToRow(isAtEnd: Bool) -> some View {
        fixedSize(horizontal: false, vertical: true)
            // A row is as high as whole points.
            .alignmentGuide(.bottom) { $0.height.rounded(.up) }
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: isAtEnd ? .bottomLeading : .topLeading)
    }
}

extension NSHostingView where Content == InteractionCard {

    /// Gives the keyboard to the first thing in the card that takes it.
    func takeKeyboard() {
        window?.makeFirstResponder(self)
        window?.selectKeyView(following: self)
    }
}
#endif
