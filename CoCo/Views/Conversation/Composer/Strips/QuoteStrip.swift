#if os(macOS)
import SwiftUI

/// What the next message quotes: closed, the newest quote and how many came before it; open, all of them,
/// newest first, uncovered by the composer's glass as its shoulder rises.
///
/// The first row stays the same one whichever quote is the newest, so only its words change.
struct QuoteStrip: View {

    /// In the order they were quoted, which is the one they are sent in.
    let quotes   : [MessageQuote]
    let recipient: String
    /// The only row waits for its words, which come when the card's glass lands on it.
    let isBlank  : Bool

    @Binding
    var isOpen: Bool

    /// Called with the row's frame, in SwiftUI's global space.
    let onEdit  : (MessageQuote, CGRect) -> Void
    let onReveal: (MessageQuote) -> Void
    let onRemove: (MessageQuote) -> Void

    @State
    private var scroll = ScrollPosition(edge: .top)

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var animation: Animation? {
        reducesMotion ? nil : ComposerBar.stripAnimation
    }

    private var isExpanded: Bool {
        isOpen && quotes.count > 1
    }

    private struct Place: Identifiable {

        enum ID: Hashable {
            case newest
            case earlier(MessageQuote.ID)
        }

        let id   : ID
        let quote: MessageQuote
    }

    private var places: [Place] {
        quotes.reversed().enumerated().map { index, quote in
            Place(id: index == 0 ? .newest : .earlier(quote.id), quote: quote)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(places) { place in
                    QuoteRow(
                        quote    : place.quote,
                        recipient: recipient,
                        others   : place.id == .newest ? quotes.count - 1 : 0,
                        isOpen   : isExpanded,
                        isBlank  : isBlank,
                        onToggle : { isOpen.toggle() },
                        onEdit   : { onEdit(place.quote, $0) },
                        onReveal : { onReveal(place.quote) },
                        onRemove : { onRemove(place.quote) }
                    )
                    .accessibilityHidden(!isExpanded && place.id != .newest)
                    .transition(.opacity)
                }
            }
        }
        .scrollPosition($scroll)
        .scrollDisabled(!isExpanded || quotes.count <= ComposerTabShade.visibleRows)
        .scrollIndicators(isExpanded ? .automatic : .hidden)
        .scrollBounceBehavior(.basedOnSize)
        .modifier(ComposerTabShade(height: ComposerTabShade.height(of: quotes.count, isExpanded: isExpanded)))
        .background {
            OutsideDismissal(isActive: isExpanded) {
                isOpen = false
            }
        }
        .animation(animation, value: isExpanded)
        .animation(isExpanded ? animation : nil, value: quotes.count)
        .onChange(of: quotes.count) {
            if quotes.count < 2 {
                isOpen = false
            }
        }
        .onChange(of: isExpanded) {
            if !isExpanded {
                withAnimation(animation) {
                    scroll.scrollTo(edge: .top)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Quotes")
    }
}
#endif
