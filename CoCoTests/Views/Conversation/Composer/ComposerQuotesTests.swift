#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Composer quotes")
struct ComposerQuotesTests {

    private let composer = ComposerViewModel(recipient: "CoCo")

    private func quote(_ text: String, note: String? = nil) -> MessageQuote {
        MessageQuote(messageID: UUID(), authorID: UUID(), text: text, note: note)
    }

    @Test("Adding, writing and removing are all told, so the draft is saved")
    func tellsEveryChange() {
        var changes = 0
        composer.onDraftChanged = { changes += 1 }
        let first = quote("a")
        composer.beginReply(to: first)
        #expect(changes == 1)
        composer.saveQuote(quote("b"))
        #expect(changes == 2)
        composer.saveQuote(first.with(note: "n"))
        #expect(changes == 3)
        #expect(composer.draftQuotes.map(\.text) == ["a", "b"])
        #expect(composer.draftQuotes.map(\.note) == ["n", nil])
        composer.removeQuote(id: first.id)
        #expect(changes == 4)
        composer.removeQuote(id: first.id)
        #expect(changes == 4)

        // Replying twice to the same message quotes it once.
        let again = MessageQuote(messageID: composer.draftQuotes[0].messageID, authorID: UUID(), text: "b")
        composer.beginReply(to: again)
        #expect(composer.draftQuotes.count == 1)
        #expect(composer.captureDraft().quotes == composer.draftQuotes)
    }

    @Test("A note is enough to send, queue or steer; a bare quote is not")
    func notesAreContent() throws {
        composer.draftQuotes = [quote("a")]
        #expect(!composer.canSend)
        #expect(composer.takeDraft() == nil)
        composer.draftQuotes.append(quote("b", note: "\nThis one"))
        #expect(composer.canSend)

        composer.isAnswering = true
        #expect(composer.canQueue)
        #expect(composer.canSteer)
        let steered = try #require(composer.steerCurrentDraft())
        #expect(steered.quotes.count == 2)
        #expect(steered.stripExcerpt == "This one")
        #expect(composer.outgoing.first?.quotes == 2)
        #expect(composer.draftQuotes.isEmpty)
    }

    @Test("Editing a waiting message brings its own quotes and none of the draft's")
    func editsWithItsOwnQuotes() throws {
        let queued = QueuedDraft(text: "queued", quotes: [])
        composer.queue       = [queued]
        composer.draft       = "being written"
        composer.draftQuotes = [quote("mine", note: "n")]
        composer.editOutgoing(id: queued.id)
        #expect(composer.draft == "queued")
        #expect(composer.draftQuotes.isEmpty)
        #expect(composer.queue.map(\.text) == ["being written"])
        #expect(composer.queue[0].quotes.map(\.note) == ["n"])

        composer.editOutgoing(id: composer.queue[0].id)
        #expect(composer.draftQuotes.map(\.note) == ["n"])
    }
}
#endif
