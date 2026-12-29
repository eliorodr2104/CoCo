#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct OpenFailureTests {

    private typealias Event = (type: ConversationEventType, summary: String)

    /// What is proposed after a turn of `events`, a second apart.
    private func proposal(_ events: [Event], since: Date = .distantPast) async throws -> MessageQuote? {
        let source = InMemoryConversationSource()
        let chat   = UUID()
        let agent  = UUID()
        await source.appendEvent(in: chat, authorID: agent, type: .toolFailed, summary: "Error: Ran old", timestamp: Date(timeIntervalSince1970: 1))
        await source.appendMessage(in: chat, authorID: nil, text: "Ship it", createdAt: Date(timeIntervalSince1970: 2))
        for (index, event) in ([(.executionStarted, "")] + events).enumerated() {
            await source.appendEvent(
                in: chat, authorID: agent, type: event.type, summary: event.summary,
                timestamp: Date(timeIntervalSince1970: 3 + Double(index))
            )
        }
        let window = try await TranscriptWindow.opening(chat, around: nil, from: source)
        let rows   = await RowPreparation.prepare(
            ConversationProjection.project(window), assistantName: "CoCo", width: 700, style: TranscriptStyle(),
            cache: LayoutMeasurementCache(), pipeline: MarkdownContent()
        ).rows
        return TranscriptController.openFailure(in: rows, since: since)
    }

    private let failed: Event = (.toolFailed, "Error: Ran git push")
    private let passed: Event = (.toolCompleted, "Ran git pull")

    @Test("Only what the last turn left broken is proposed, once it is over")
    func lastTurn() async throws {
        #expect(try await proposal([passed, failed, (.executionCompleted, "")])?.excerpt == "git push")
        #expect(try await proposal([failed, (.toolCompleted, "Thought: Never mind"), (.executionCompleted, "")]) != nil)
        // It broke off with something still wrong.
        #expect(try await proposal([failed, passed, (.executionFailed, "Failed")])?.excerpt == "git push")

        #expect(try await proposal([passed, failed]) == nil)
        #expect(try await proposal([failed, passed, (.executionCompleted, "")]) == nil)
        #expect(try await proposal([failed, (.executionStopped, "")]) == nil)
        #expect(try await proposal([(.executionFailed, "Failed")]) == nil)
        #expect(try await proposal([failed, (.executionCompleted, "")], since: Date(timeIntervalSince1970: 60)) == nil)
    }

    private func failure() -> MessageQuote {
        MessageQuote(messageID: UUID(), authorID: UUID(), text: "git push", kind: .failure(title: "git push", exitCode: 1), note: ToolFailure.request)
    }

    @Test("Taken, a proposal is in the message in the same place; removed, it does not come back")
    func taken() {
        let composer = ComposerViewModel(recipient: "CoCo")
        let failure  = failure()
        composer.offer(failure)
        #expect(FailureStrip.Contents(composer)?.isOffer == true && !composer.canSend)

        composer.takeOffer()
        #expect(composer.draftQuotes == [failure] && composer.offeredFailure == nil && composer.canSend)
        #expect(FailureStrip.Contents(composer)?.failures.map(\.id) == [failure.id])

        composer.removeQuote(id: failure.id)
        composer.offer(failure)
        #expect(composer.offeredFailure == nil)
    }

    @Test("A proposal goes when it is turned down or something else is written, and not when the chat changes")
    func declined() {
        let composer = ComposerViewModel(recipient: "CoCo")
        for settle in [{ composer.declineOffer() }, { composer.draft = "a" }] {
            let failure = failure()
            composer.offer(failure)
            #expect(composer.offeredFailure == failure)
            settle()
            #expect(composer.offeredFailure == nil)
            composer.draft = ""
            composer.offer(failure)
            #expect(composer.offeredFailure == nil)
        }
        let failure = failure()
        composer.offer(failure)
        composer.applyDraft(ThreadDraft(text: "Elsewhere"))
        #expect(composer.offeredFailure == nil)
        composer.applyDraft(ThreadDraft())
        composer.offer(failure)
        #expect(composer.offeredFailure == failure)
        composer.offer(nil)
        #expect(composer.offeredFailure == nil)
    }
}
#endif
