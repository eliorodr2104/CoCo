#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Quote card")
struct QuoteCardModelTests {

    private let composer = ComposerViewModel(recipient: "CoCo")
    private let model    = QuoteCardModel()
    private let quote    = MessageQuote(messageID: UUID(), authorID: UUID(), text: "words")

    private func open(_ quote: MessageQuote? = nil) {
        model.open(quote ?? self.quote, from: nil, in: composer) { nil }
    }

    @Test("Saving is done at once, whatever becomes of the motion")
    func savesFirst() throws {
        var ends: [Bool] = []
        model.onEnd = { ends.append($0) }
        open()
        model.note = "  why?\n"
        model.save()
        #expect(composer.draftQuotes.map(\.note) == ["why?"])
        model.save()
        model.cancel()
        #expect(composer.draftQuotes.count == 1)

        model.close()
        #expect(model.card == nil)
        #expect(ends == [true])
    }

    @Test("The rows change when the glass gets there and not before; a first row is blank until then")
    func changesTheRowsOnLanding() {
        open()
        model.note = "one"
        model.save()
        #expect(model.shownQuotes(in: composer).isEmpty)
        model.makeRoom()
        #expect(model.shownQuotes(in: composer).count == 1)
        #expect(model.isRowBlank)
        model.land()
        #expect(!model.isRowBlank)
        #expect(model.landings == 1)
        model.close()

        // Another note for the same quote, over a row that is there.
        open()
        model.note = "two"
        model.save()
        #expect(composer.draftQuotes.map(\.note) == ["two"])
        model.makeRoom()
        #expect(model.shownQuotes(in: composer).map(\.note) == ["one"])
        #expect(!model.isRowBlank)
        #expect(model.shownQuotes(in: ComposerViewModel(recipient: "CoCo")).isEmpty)
        model.land()
        #expect(model.shownQuotes(in: composer).map(\.note) == ["two"])
        model.close()

        // Sent before the glass is there, or closed: nothing is left of what was held.
        open()
        model.save()
        composer.draftQuotes = []
        #expect(model.shownQuotes(in: composer).isEmpty)
        open()
        model.cancel()
        model.land()
        #expect(model.landings == 2)
    }

    @Test("Opened again, it edits the quote in its place")
    func editsInPlace() throws {
        composer.draftQuotes = [
            quote, MessageQuote(messageID: UUID(), authorID: nil, text: "other", note: "n"),
        ]
        open()
        #expect(model.card?.isNew == false)
        model.note = "new"
        model.save()
        #expect(composer.draftQuotes.map(\.note) == ["new", "n"])

        // The same words selected once more are the same quote.
        open(MessageQuote(messageID: quote.messageID, authorID: quote.authorID, text: quote.text))
        #expect(model.card?.quote.id == quote.id)
        #expect(model.note == "new")
        model.remove()
        #expect(composer.draftQuotes.map(\.text) == ["other"])
    }

    @Test("A click elsewhere closes it only with nothing new written; Escape always, and keeps the words")
    func keepsWhatWasWritten() throws {
        open()
        model.clickOutside()
        #expect(model.phase == .returning)
        open()
        model.note = "half a thought"
        model.clickOutside()
        #expect(model.isOpen)
        model.cancel()
        #expect(!model.isOpen)
        #expect(composer.draftQuotes.isEmpty)

        open()
        #expect(model.note == "half a thought")
        #expect(!model.isChanged)
        model.save()
        open()
        #expect(model.note == "half a thought")
        #expect(composer.draftQuotes.count == 1)
    }

    @Test("A late end of an earlier card does not close the next one")
    func endsItsOwnCard() throws {
        open()
        let first = try #require(model.card?.id)
        open(MessageQuote(messageID: UUID(), authorID: nil, text: "next"))
        model.finish(first)
        #expect(model.isOpen)
    }

    @Test("Another chat closes it at once, and its draft has none of the quote")
    func closesWithTheChat() {
        let conversation = ConversationViewModel(
            conversationID  : UUID(),
            source          : InMemoryConversationSource(),
            workspace       : SystemWorkspaceOpening(),
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
        )
        let first = conversation.conversationID
        conversation.quoteCard.open(quote, from: nil, in: conversation.composer) { nil }
        conversation.quoteCard.note = "unsaved"
        conversation.openConversation(UUID())
        #expect(conversation.quoteCard.card == nil)
        #expect(conversation.composer.draftQuotes.isEmpty)
        #expect(conversation.snapshotDrafts()[first]?.quotes.isEmpty != false)
    }
}
#endif
