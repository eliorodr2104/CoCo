#if os(macOS)
import Observation
import SwiftUI

/// The card where the person writes about a passage before it goes with their next message.
///
/// It holds what is being written and what the card is doing. Saving is done with the first call: the glass
/// going into the composer comes after, and nothing depends on its getting there.
@Observable
@MainActor
final class QuoteCardModel {

    struct Card: Identifiable {

        let id = UUID()
        let quote   : MessageQuote
        /// Not in the composer yet.
        let isNew   : Bool
        let origin  : QuoteOrigin?
        /// Where the words are by the time the card goes back to them.
        let goesBack: () -> QuoteOrigin?

        fileprivate let composer: ComposerViewModel
    }

    enum Phase {
        case open
        /// Back to where it came from.
        case returning
        /// Into the composer.
        case landing
    }

    private(set) var card : Card?
    private(set) var phase = Phase.open

    var note = ""

    /// What the composer's rows go on showing until the glass gets there: the quotes as they were before.
    private var held: [MessageQuote]?

    /// The row of the first quote is there, and its words come when the glass does.
    private(set) var isRowBlank = false

    /// Quotes the composer's glass has taken in so far.
    private(set) var landings = 0

    /// Called as the card goes, with whether its quote is in the composer.
    @ObservationIgnored
    var onEnd: (_ isSaved: Bool) -> Void = { _ in }

    /// What was written and not saved, kept while the app runs for when the same words are quoted again.
    @ObservationIgnored
    private var unsaved: [Passage: String] = [:]

    @ObservationIgnored
    private var opened = ""

    private struct Passage: Hashable {

        let messageID: UUID
        let text     : String

        init(_ quote: MessageQuote) {
            messageID = quote.messageID
            text      = quote.text
        }
    }

    var isOpen: Bool {
        card != nil && phase == .open
    }

    /// The quotes the rows of `composer` show now.
    func shownQuotes(in composer: ComposerViewModel) -> [MessageQuote] {
        guard let held, card?.composer === composer, !composer.draftQuotes.isEmpty else { return composer.draftQuotes }

        return held
    }

    var isChanged: Bool {
        note != opened
    }

    /// Opens the card on `quote`, or on the one of `composer` that already has the same words.
    func open(
        _ quote      : MessageQuote,
        from origin  : QuoteOrigin?,
        in composer  : ComposerViewModel,
        goesBack     : @escaping () -> QuoteOrigin?
    ) {
        close()
        let known = composer.draftQuotes.first { $0.id == quote.id }
            ?? composer.draftQuotes.first { Passage($0) == Passage(quote) }
        let shown = known ?? quote
        note      = unsaved[Passage(shown)] ?? shown.note ?? ""
        opened    = note
        phase     = .open
        card      = Card(
            quote   : shown,
            isNew   : known == nil,
            origin  : origin,
            goesBack: goesBack,
            composer: composer
        )
    }

    func save() {
        guard let card, phase == .open else { return }

        unsaved[Passage(card.quote)] = nil
        held = card.composer.draftQuotes
        card.composer.saveQuote(card.quote.with(note: note))
        phase = .landing
    }

    func remove() {
        guard let card, phase == .open else { return }

        unsaved[Passage(card.quote)] = nil
        card.composer.removeQuote(id: card.quote.id)
        phase = .returning
    }

    func cancel() {
        guard phase == .open else { return }

        keepUnsaved()
        phase = .returning
    }

    /// A click elsewhere never costs what was just written.
    func clickOutside() {
        if !isChanged {
            cancel()
        }
    }

    /// Gone at once, as when another chat opens.
    func close() {
        guard let card else { return }

        if phase == .open {
            keepUnsaved()
        }
        finish(card.id)
    }

    // MARK: - Told by the card's view

    /// The glass is close enough for the composer to make room for a first row.
    func makeRoom() {
        if held?.isEmpty == true {
            held       = nil
            isRowBlank = true
        }
    }

    /// The glass is there: the rows say what was saved.
    func land() {
        release()
        if phase == .landing {
            landings += 1
        }
    }

    func release() {
        held       = nil
        isRowBlank = false
    }

    func finish(_ id: Card.ID) {
        guard let card, card.id == id else { return }

        let isSaved = phase == .landing
        release()
        self.card   = nil
        onEnd(isSaved)
    }

    private func keepUnsaved() {
        guard let card, isChanged else { return }

        unsaved[Passage(card.quote)] = note
    }
}
#endif
