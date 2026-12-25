#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// What the light on the composer's rim listens to.
@MainActor
@Suite("Conversation signals")
struct ConversationSignalsTests {

    @Test("A tool counts once, however many times it reports")
    func toolsCountOnce() async {
        var started = 0
        let adapter = ProviderTurnAdapter(
            store         : InMemoryConversationSource(),
            conversationID: UUID(),
            onToolStarted : { started += 1 },
            onRefresh     : {}
        )
        await adapter.consume(.toolCall(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "a", status: .pending)))
        await adapter.consume(.toolCallUpdate(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "a", status: .completed)))
        await adapter.consume(.toolCallUpdate(sessionID: "s", update: ProviderToolCallUpdate(toolCallID: "b", status: .inProgress)))
        #expect(started == 2)
    }
}
#endif
