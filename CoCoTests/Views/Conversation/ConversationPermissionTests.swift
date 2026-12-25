#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// What a chat does with the permissions its agent asks for, from the request to the answer the agent gets.
@MainActor
struct ConversationPermissionTests {

    private typealias Turns = ConversationTurnIsolationTests

    nonisolated private static let always = ProviderPermissionOption(optionID: "always", name: "Allow for this session", kind: .allowAlways)
    nonisolated private static let once   = ProviderPermissionOption(optionID: "once", name: "Allow", kind: .allowOnce)
    nonisolated private static let reject = ProviderPermissionOption(optionID: "reject", name: "Reject", kind: .rejectOnce)

    /// A chat whose agent is answering in session `sess`, in a folder of its own.
    @MainActor
    private struct Chat {
        let vm         : ConversationViewModel
        let bridge      = ProviderPermissionBridge()
        let policy      = ProviderPermissionPolicy(storageURL: nil)
        let diagnostics = ProviderDiagnosticsStore()
        let source      = InMemoryConversationSource()
        let gate        = Turns.AsyncGate()
        let folder     : URL
        let id          = UUID()

        init() async throws {
            folder = FileManager.default.temporaryDirectory.appending(path: "coco-permissions-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let gate   = gate
            let client = Turns.ScriptedFakeProviderClient(provider: .codex, sessionID: "sess", promptHandler: { _, _ in
                await gate.enterAndWait()
                return .success("end_turn")
            })
            vm = ConversationViewModel(
                conversationID  : id,
                source          : source,
                workspace       : Turns.NoopWorkspaceOpening(),
                acpRegistry     : ProviderRegistry(
                    profiles         : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                    permissionHandler: bridge,
                    diagnostics      : diagnostics,
                    profileStore     : ProviderProfileStore(fileURL: nil),
                    mcpStore         : MCPServerStore(fileURL: nil),
                    clientFactory    : { _, _, _ in client }
                ),
                permissionBridge: bridge,
                permissionPolicy: policy
            )
            vm.takePermissionRequests()
            let folder = folder
            vm.workingDirectoryProvider = { _ in folder }
            vm.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .medium))
            vm.composer.draft = "Go"
            vm.sendOrQueue()
            await gate.waitUntilEntered()
        }

        func ask(
            _ requestID: Int,
            session    : String = "sess",
            file       : String = "a.txt",
            options    : [ProviderPermissionOption] = [always, once, reject]
        ) -> Task<String?, Never> {
            let request = ProviderPermissionRequest(
                requestID: .int(requestID),
                sessionID: session,
                toolCall : ProviderToolCallUpdate(toolCallID: "call-\(requestID)", title: "Edit file", kind: .edit, locations: [file, "b.txt"]),
                options  : options,
                provider : .codex
            )
            return Task { await bridge.chooseOption(for: request) }
        }

        func cards() async -> [AgentInteraction] {
            await source.exportState().events[id]?.compactMap(\.interaction) ?? []
        }

        /// The card of the `count`th request, once it is in the transcript.
        func card(_ count: Int) async throws -> AgentInteraction {
            for _ in 0 ..< 300 {
                let cards = await cards()
                if cards.count >= count { return cards[count - 1] }
                try await Task.sleep(for: .milliseconds(10))
            }
            return try #require(nil, "Card \(count) never came")
        }

        func press(_ action: AgentInteractionAction) {
            vm.transcript.onInteractionAction?(action)
        }

        func finish() async {
            await gate.release()
            for _ in 0 ..< 300 where !vm.runningConversationIDs.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
            #expect(vm.runningConversationIDs.isEmpty)
            try? FileManager.default.removeItem(at: folder)
        }
    }

    @Test("The card says everything the call acts on")
    func cardShowsEveryTarget() async throws {
        let chat   = try await Chat()
        let answer = chat.ask(1)
        let card   = try await chat.card(1)
        #expect(card.promptText == "Edit file")
        #expect(card.detailText == "a.txt\nb.txt")
        #expect(card.canRemember)

        chat.press(.choosePermission(interactionID: card.id, optionID: "reject"))
        #expect(await answer.value == "reject")
        await chat.finish()
    }

    @Test("A request from a session that no turn owns is refused and noted, and never reaches the chat on screen")
    func unknownSessionsAreRefused() async throws {
        let chat = try await Chat()
        // A rule of the chat on screen must not answer for a stranger either.
        let known = chat.ask(1)
        chat.press(.rememberPermission(interactionID: try await chat.card(1).id, decision: .allow))
        #expect(await known.value == "once")

        #expect(await chat.ask(2, session: "stranger").value == nil)
        #expect(await chat.ask(3, session: "").value == nil)
        #expect(chat.vm.pendingPermission == nil)
        #expect(!chat.vm.composer.isAwaitingPermission)
        #expect(await chat.cards().count == 1)

        var noted: [ProviderDiagnosticEvent] = []
        for _ in 0 ..< 100 where noted.count < 2 {
            try await Task.sleep(for: .milliseconds(10))
            noted = await chat.diagnostics.snapshot(for: .codex).filter { $0.phase == .permission }
        }
        #expect(noted.compactMap(\.correlationID).sorted() == ["2", "3"])
        #expect(noted.allSatisfy { $0.withheldContent && !$0.outcome.contains("stranger") })

        await chat.finish()
        // The turn is over: its session is nobody's now.
        #expect(await chat.ask(4).value == nil)
        #expect(await chat.cards().count == 1)
    }

    @Test("Two requests of one session wait in line: the second is shown once the first is answered")
    func parallelRequestsQueue() async throws {
        let chat  = try await Chat()
        let first = chat.ask(1)
        let card  = try await chat.card(1)
        let second = chat.ask(2)
        try await Task.sleep(for: .milliseconds(100))
        #expect(chat.vm.pendingPermission?.requestID == 1)
        #expect(await chat.cards().map(\.isPending) == [true])

        chat.press(.choosePermission(interactionID: card.id, optionID: "once"))
        #expect(await first.value == "once")
        let next = try await chat.card(2)
        #expect(next.isPending)
        #expect(chat.vm.pendingPermission?.requestID == 2)
        #expect(chat.vm.composer.isAwaitingPermission)

        chat.press(.choosePermission(interactionID: next.id, optionID: "reject"))
        #expect(await second.value == "reject")
        #expect(!chat.vm.composer.isAwaitingPermission)
        await chat.finish()
    }

    @Test("Stop cancels the request on screen and the ones in line")
    func stopEmptiesTheQueue() async throws {
        let chat   = try await Chat()
        let first  = chat.ask(1)
        _ = try await chat.card(1)
        let second = chat.ask(2)
        try await Task.sleep(for: .milliseconds(50))

        chat.vm.stop()
        #expect(await first.value == nil)
        #expect(await second.value == nil)
        #expect(chat.bridge.pendingRequest == nil)
        await chat.finish()
        #expect(await chat.cards().map(\.resolution) == [.cancelled])
    }

    @Test("A withdrawn request closes its card, which can neither approve nor save a rule any more")
    func withdrawnRequestsAreInert() async throws {
        let chat   = try await Chat()
        let answer = chat.ask(1)
        let card   = try await chat.card(1)
        chat.bridge.cancelPending()
        #expect(await answer.value == nil)

        chat.press(.choosePermission(interactionID: card.id, optionID: "once"))
        chat.press(.rememberPermission(interactionID: card.id, decision: .allow))
        try await Task.sleep(for: .milliseconds(100))
        #expect(await chat.cards().map(\.resolution) == [.cancelled])
        #expect(await chat.policy.allRules().isEmpty)
        #expect(!chat.vm.composer.isAwaitingPermission)
        await chat.finish()
    }

    @Test("Only CoCo's own command saves a rule: the agent's \"allow always\" does not")
    func onlyRememberSavesARule() async throws {
        let chat  = try await Chat()
        let first = chat.ask(1)
        chat.press(.choosePermission(interactionID: try await chat.card(1).id, optionID: "always"))
        #expect(await first.value == "always")
        #expect(await chat.policy.allRules().isEmpty)

        // The same action asks again, and what waits behind it already finds the rule.
        let second = chat.ask(2)
        let card   = try await chat.card(2)
        let third  = chat.ask(3)
        let other  = chat.ask(4, file: "other.txt")
        chat.press(.rememberPermission(interactionID: card.id, decision: .allow))
        #expect(await second.value == "once")
        #expect(await third.value == "once")
        #expect(await chat.policy.allRules().map(\.decision) == [.allow])

        // The same title on another file is another action.
        let asked = try await chat.card(4)
        #expect(asked.isPending)
        chat.press(.choosePermission(interactionID: asked.id, optionID: nil))
        #expect(await other.value == nil)
        await chat.finish()
    }
}
#endif
