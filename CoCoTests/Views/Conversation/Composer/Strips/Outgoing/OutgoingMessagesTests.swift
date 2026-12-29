#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Waiting messages")
struct OutgoingMessagesTests {

    private func composer() -> ComposerViewModel {
        let composer = ComposerViewModel(recipient: "CoCo")
        composer.queue          = ["A", "B", "C"].map { QueuedDraft(text: $0) }
        composer.waitingSteered = [QueuedDraft(text: "S")]
        return composer
    }

    @Test("Steered messages come first, and a queued one moves within the queue alone")
    func ordersAndMoves() {
        let composer = composer()
        #expect(composer.outgoing.map(\.text) == ["S", "A", "B", "C"])

        composer.moveQueued(id: composer.queue[2].id, to: 0)
        #expect(composer.outgoing.map(\.text) == ["S", "C", "A", "B"])

        composer.moveQueued(id: composer.queue[0].id, to: 3)
        #expect(composer.outgoing.map(\.text) == ["S", "C", "A", "B"])
    }

    @Test("Editing a waiting message puts what was being written in its place")
    func editKeepsTheDraft() {
        let composer = composer()
        composer.draft = "Half written"
        composer.editOutgoing(id: composer.queue[1].id)
        #expect(composer.draft == "B")
        #expect(composer.queue.map(\.text) == ["A", "Half written", "C"])
    }

    @Test("Only a steered message that joins the conversation is taken in by the glass")
    func acceptedIsNotDropped() {
        let composer = composer()
        let second   = QueuedDraft(text: "S2")
        composer.waitingSteered.append(second)
        composer.dropOutgoing(id: composer.waitingSteered[0].id)
        #expect(composer.acceptedSteer == nil)

        composer.editOutgoing(id: second.id)
        #expect(composer.acceptedSteer == nil)

        composer.waitingSteered = [QueuedDraft(text: "S3"), QueuedDraft(text: "S4")]
        composer.takeSteered(id: composer.waitingSteered[1].id)
        #expect(composer.acceptedSteer?.message.text == "S4")
        #expect(composer.acceptedSteer?.row == 1)
        #expect(composer.waitingSteered.map(\.text) == ["S3"])
    }

    @Test("A dragged row stays within the queue, and the rows it passes make room")
    func reorders() {
        let row  = ComposerTab.height
        var drag = OutgoingReorder(id: UUID(), origin: 1, range: 1...3)

        drag.travel = row * 0.4
        #expect(drag.target == 1)

        drag.travel = row * 1.6
        #expect(drag.target == 3)
        #expect((0...3).map { drag.offset(of: $0) } == [0, row * 1.6, -row, -row])

        drag.travel = -row * 5
        #expect(drag.target == 1)
        #expect(drag.offset(of: 1) == 0)

        drag.travel = row * 9
        #expect(drag.offset(of: 1) == row * 2)
    }

    @Test("One row closed, five at most open")
    func height() {
        let row = ComposerTab.height
        #expect(ComposerTabShade.height(of: 6, isExpanded: false) == row)
        #expect(ComposerTabShade.height(of: 3, isExpanded: true) == row * 3)
        #expect(ComposerTabShade.height(of: 9, isExpanded: true) == row * 5)
    }
}
#endif
