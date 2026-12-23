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
        let adapter = ACPTurnAdapter(
            store         : InMemoryConversationSource(),
            conversationID: UUID(),
            onToolStarted : { started += 1 },
            onRefresh     : {}
        )
        await adapter.consume(.toolCall(sessionID: "s", update: ACPToolCallUpdate(toolCallID: "a", status: .pending)))
        await adapter.consume(.toolCallUpdate(sessionID: "s", update: ACPToolCallUpdate(toolCallID: "a", status: .completed)))
        await adapter.consume(.toolCallUpdate(sessionID: "s", update: ACPToolCallUpdate(toolCallID: "b", status: .inProgress)))
        #expect(started == 2)
    }

    @Test("The composer waits from the moment the agent asks until it has an answer")
    func waitsForPermission() async {
        let bridge       = ACPPermissionBridge()
        let conversation = ConversationViewModel(
            conversationID  : UUID(),
            source          : InMemoryConversationSource(),
            workspace       : SystemWorkspaceOpening(),
            permissionBridge: bridge,
            permissionPolicy: ACPPermissionPolicy(storageURL: nil)
        )
        #expect(!conversation.composer.isAwaitingPermission)

        let answer = Task {
            await bridge.chooseOption(
                for: ACPPermissionRequest(requestID: 1, sessionID: "s", toolCall: nil, options: [])
            )
        }
        let deadline = ContinuousClock.now + .seconds(3)
        while !conversation.composer.isAwaitingPermission, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(conversation.composer.isAwaitingPermission)

        bridge.respond(optionID: nil)
        _ = await answer.value
        #expect(!conversation.composer.isAwaitingPermission)
    }
}
#endif
