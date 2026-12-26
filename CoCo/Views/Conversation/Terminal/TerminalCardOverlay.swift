#if os(macOS)
import SwiftUI

/// Shows the terminal of the chat on screen over its composer, as wide as it.
///
/// It is placed by layout alone, with nothing measured. As the composer grows only `ClearOfComposer` is made again, and
/// the card moves without being drawn anew. Escape and a press elsewhere are left alone: both belong to what runs in it.
struct TerminalCardOverlay: View {

    let terminals: TerminalWorkspaceModel
    let scope    : TerminalScope
    let composer : ComposerViewModel
    let quoteCard: QuoteCardModel
    let diffCard : DiffCardModel
    let onDocked : () -> Void
    let onChooseFolder: (() -> Void)?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var card: TerminalWorkspaceModel.Card? { terminals.card(in: scope) }

    var body: some View {
        // It takes the room it is given and asks for none, as the other cards.
        Color.clear
            .allowsHitTesting(false)
            .overlay(alignment: .bottom) {
                ComposerGlassContainer {
                    ZStack(alignment: .bottom) {
                        if let card {
                            TerminalCardView(
                                card          : card,
                                terminals     : terminals,
                                onDocked      : onDocked,
                                onChooseFolder: onChooseFolder,
                                onClose       : close
                            )
                            .id(card.id)
                            .transition(TerminalCardReveal(reducesMotion: reducesMotion))
                        }
                    }
                }
                .animation(reducesMotion ? TerminalCardReveal.reduced : TerminalCardReveal.opening, value: card?.id)
                .frame(maxWidth: ConversationLayout.columnWidth)
                .padding(.horizontal, 8)
                .padding(.top, QuoteCardPlacement.gap)
                .modifier(ClearOfComposer(composer: composer))
                // Another chat's is there at once, and the one before is gone with its view.
                .id(scope.threadID)
            }
            // One thing at a time over the conversation.
            .onChange(of: card?.id) { _, id in
                guard id != nil else { return }

                quoteCard.cancel()
                diffCard.cancel()
            }
            .onChange(of: quoteCard.isOpen || diffCard.isOpen) { _, isOpen in
                if isOpen { terminals.hideCard(in: scope) }
            }
    }

    private func close() {
        terminals.hideCard(in: scope)
        composer.requestFocus()
    }
}

/// Keeps the card over the composer, however tall that is.
private struct ClearOfComposer: ViewModifier {

    let composer: ComposerViewModel

    func body(content: Content) -> some View {
        content.padding(.bottom, max(composer.height - ConversationLayout.dockFadeHeight, 0) + QuoteCardPlacement.gap)
    }
}
#endif
