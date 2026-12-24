#if os(macOS)
import Foundation
import Observation

/// Whether the changes are open over the composer, and the words they opened from. What they show is
/// `GitChangesViewModel`'s.
@Observable
@MainActor
final class DiffCardModel {

    struct Card: Identifiable {

        let id = UUID()
        /// The words that were pressed, where they are by now; nil once they are not in sight.
        let words: () -> QuoteOrigin?
    }

    enum Phase {
        case open
        /// Back into its words.
        case returning
    }

    private(set) var card : Card?
    private(set) var phase = Phase.open

    var isOpen: Bool { card != nil && phase == .open }

    func open(from words: @escaping () -> QuoteOrigin?) {
        phase = .open
        card  = Card(words: words)
    }

    /// The words that open it close it too.
    func toggle(from words: @escaping () -> QuoteOrigin?) {
        isOpen ? cancel() : open(from: words)
    }

    func cancel() {
        if card != nil { phase = .returning }
    }

    /// Gone at once, as when another chat opens, or told by its view that it is back.
    func close(_ id: Card.ID? = nil) {
        if id == nil || id == card?.id { card = nil }
    }
}
#endif
