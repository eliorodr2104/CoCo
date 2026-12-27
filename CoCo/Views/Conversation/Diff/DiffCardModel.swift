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
    /// Whether a light runs around the glass: once it has come to rest, and never on its way there or back.
    private(set) var isLit = false

    var isOpen: Bool { card != nil && phase == .open }

    func open(from words: @escaping () -> QuoteOrigin?) {
        phase = .open
        isLit = false
        card  = Card(words: words)
    }

    /// The words that open it close it too.
    func toggle(from words: @escaping () -> QuoteOrigin?) {
        isOpen ? cancel() : open(from: words)
    }

    /// A press on a file outside the card: it opens it, brings that file into one that is open, and closes it when
    /// the file is the one it shows.
    func press(_ file: GitFileChange, of changes: GitChangesViewModel, from words: @escaping () -> QuoteOrigin?) {
        let isShown = isOpen && changes.selectedPath == file.path
        changes.select(file)
        if isShown { cancel() } else if !isOpen { open(from: words) }
    }

    func cancel() {
        isLit = false
        if card != nil { phase = .returning }
    }

    /// Told by the view that the glass is at rest in its place.
    func light(_ id: Card.ID) {
        if isOpen, id == card?.id { isLit = true }
    }

    func putOut(_ id: Card.ID) {
        if id == card?.id { isLit = false }
    }

    /// Gone at once, as when another chat opens, or told by its view that it is back.
    func close(_ id: Card.ID? = nil) {
        guard id == nil || id == card?.id else { return }

        card  = nil
        isLit = false
    }
}
#endif
