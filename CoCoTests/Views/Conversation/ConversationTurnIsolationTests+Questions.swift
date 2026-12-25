#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// What becomes of the questions agents ask: whose chat they are shown in, how they are answered and when they go.
extension ConversationTurnIsolationTests {

    private static func question(_ prompt: String, options: [AgentInteraction.ChoiceOption] = [.init(id: "a", label: "First"), .init(id: "b", label: "Second")]) -> AgentInteraction {
        AgentInteraction(kind: .question(prompt: prompt, detail: nil, options: options, allowsMultipleSelection: false, allowsOther: true))
    }

    private func ask(_ question: AgentInteraction, in session: String, on bridge: ProviderPermissionBridge) -> Task<AgentInteraction.Resolution, Never> {
        Task { await bridge.answer(question, in: session, of: .codex) }
    }

    private func cards(_ id: UUID, in source: InMemoryConversationSource) async -> [AgentInteraction] {
        await source.exportState().events[id]?.compactMap(\.interaction) ?? []
    }

    /// The cards of `id` once there are `count` and all are answered or none is.
    private func cards(_ count: Int, of id: UUID, pending: Bool, in source: InMemoryConversationSource) async -> [AgentInteraction] {
        for _ in 0 ..< 300 {
            let found = await cards(id, in: source)
            if found.count == count, found.allSatisfy({ $0.isPending == pending }) { return found }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return await cards(id, in: source)
    }

    @Test("A question is shown in the chat that asks it, never in the one on screen, and answered there")
    func questionsStayWithTheirThread() async throws {
        let pair = try await makePair()
        let vm   = pair.vm

        // B is on screen while A asks.
        let answerA = ask(Self.question("From A"), in: "sess", on: pair.bridge)
        #expect(await waitUntil { status(pair.threadA, in: pair.sidebar) == .waiting })
        let cardA = try #require(await cards(1, of: pair.threadA, pending: true, in: pair.source).first)
        #expect(cardA.promptText == "From A")
        #expect(await cards(pair.threadB, in: pair.source).isEmpty)
        #expect(!vm.composer.isAwaitingPermission)
        #expect(status(pair.threadB, in: pair.sidebar) == .working)

        let answerB = ask(Self.question("From B"), in: "sess-2", on: pair.bridge)
        #expect(await waitUntil { vm.composer.isAwaitingPermission })
        #expect(await cards(1, of: pair.threadB, pending: true, in: pair.source).map(\.promptText) == ["From B"])

        show(pair.threadA, pair)
        #expect(vm.composer.isAwaitingPermission)
        vm.transcript.onInteractionAction?(.submitQuestion(interactionID: cardA.id, optionIDs: ["b"], otherText: nil))
        #expect(await answerA.value == .answered(optionIDs: ["b"], labels: ["Second"], otherText: nil))
        #expect(!vm.composer.isAwaitingPermission)
        #expect(status(pair.threadA, in: pair.sidebar) == .working)
        #expect(status(pair.threadB, in: pair.sidebar) == .waiting)
        #expect(await cards(1, of: pair.threadA, pending: false, in: pair.source).first?.outcomeSummary == "Second")

        // Stopping A leaves B's question alone.
        vm.stop()
        #expect(await cards(1, of: pair.threadB, pending: true, in: pair.source).count == 1)
        show(pair.threadB, pair)
        #expect(vm.composer.isAwaitingPermission)
        vm.stop()
        #expect(await answerB.value == .cancelled)
        #expect(await cards(1, of: pair.threadB, pending: false, in: pair.source).map(\.resolution) == [.cancelled])
        #expect(!vm.composer.isAwaitingPermission)
        await finish(pair)
    }

    @Test("A question of a session no turn owns is refused, and one nobody shows is not left waiting")
    func strangersAskNothing() async throws {
        let pair = try await makePair()
        #expect(await ask(Self.question("Who?"), in: "stranger", on: pair.bridge).value == .cancelled)
        #expect(await pair.bridge.answer(Self.question("Who?"), in: "sess", of: .claudeCode) == .cancelled)
        #expect(await cards(pair.threadA, in: pair.source).isEmpty)
        #expect(await cards(pair.threadB, in: pair.source).isEmpty)
        #expect(!pair.vm.composer.isAwaitingPermission)
        await finish(pair)
        // The turn is over: its session is nobody's now.
        #expect(await ask(Self.question("Late"), in: "sess", on: pair.bridge).value == .cancelled)

        #expect(await ProviderPermissionBridge().answer(Self.question("Nobody"), in: "sess", of: .codex) == .cancelled)
    }

    /// Everything but an answer after which a card is only history.
    enum QuestionEnding: CaseIterable, Sendable {
        case skipped, withdrawn, turnOver, chatDeleted
    }

    @Test("A question that is over closes its card, which answers nothing any more", arguments: QuestionEnding.allCases)
    func questionsEnd(ending: QuestionEnding) async throws {
        let pair   = try await makePair()
        let vm     = pair.vm
        let answer = ask(Self.question("Which?"), in: "sess-2", on: pair.bridge)
        let card   = try #require(await cards(1, of: pair.threadB, pending: true, in: pair.source).first)
        switch ending {
        case .skipped:     vm.transcript.onInteractionAction?(.cancel(interactionID: card.id))
        case .withdrawn:   answer.cancel()
        case .turnOver:    await pair.gateB.release()
        case .chatDeleted: vm.discardConversation(pair.threadB)
        }
        #expect(await answer.value == .cancelled)
        vm.transcript.onInteractionAction?(.submitQuestion(interactionID: card.id, optionIDs: ["a"], otherText: nil))
        #expect(await waitUntil { !vm.composer.isAwaitingPermission })
        #expect(await cards(1, of: pair.threadB, pending: false, in: pair.source).map(\.resolution) == [.cancelled])
        await finish(pair)
    }

    @Test("A question withdrawn before it was asked never becomes a card")
    func withdrawnBeforeItIsAsked() async throws {
        let pair   = try await makePair()
        let answer = ask(Self.question("Which?"), in: "sess-2", on: pair.bridge)
        answer.cancel()
        #expect(await answer.value == .cancelled)
        #expect(!pair.vm.composer.isAwaitingPermission)
        #expect(await cards(pair.threadB, in: pair.source).isEmpty)
        await finish(pair)
    }

    @Test("Two choices with one ID are the agent's mistake, and no reason to crash")
    func takesChoicesNamedAlike() async throws {
        let pair     = try await makePair()
        let question = Self.question("Which?", options: [.init(id: "a", label: "First"), .init(id: "a", label: "Again")])
        let answer   = ask(question, in: "sess-2", on: pair.bridge)
        // At once, before the card is even written.
        #expect(await waitUntil { pair.vm.composer.isAwaitingPermission })
        pair.vm.transcript.onInteractionAction?(.submitQuestion(interactionID: question.id, optionIDs: ["a"], otherText: "x"))
        #expect(await answer.value == .answered(optionIDs: ["a"], labels: ["First"], otherText: "x"))
        await finish(pair)
    }

    @Test("From the agent's form to the card and back, with everything the app uses in between")
    func answersTheAgentsForm() async throws {
        let folder    = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bridge    = ProviderPermissionBridge()
        let source    = InMemoryConversationSource()
        let chat      = UUID()
        let transport = ScriptedACPTransport { message, transport in
            func reply(_ id: Int, _ result: String) async {
                await transport.emitRaw(Data(#"{"jsonrpc":"2.0","id":\#(id),"result":\#(result)}"#.utf8))
            }
            guard let id = message["id"]?.intValue else { return }
            switch message["method"]?.stringValue {
            case "initialize":     await reply(id, #"{"protocolVersion":1}"#)
            case "session/new":    await reply(id, #"{"sessionId":"live"}"#)
            case "session/prompt":
                #expect(id != 77)
                await transport.emitRaw(Data(
                    #"{"jsonrpc":"2.0","id":77,"method":"elicitation/create","params":{"mode":"form","sessionId":"live","message":"Which color?","requestedSchema":{"type":"object","properties":{"q":{"type":"string","oneOf":[{"const":"r","title":"Red"},{"const":"b","title":"Blue"}]},"q_custom":{"type":"string"}}}}}"#.utf8
                ))
            case nil where id == 77:
                // Answered, it ends its turn.
                let prompt = await transport.sentMessages().first { $0["method"]?.stringValue == "session/prompt" }
                if let prompt = prompt?["id"]?.intValue { await reply(prompt, #"{"stopReason":"end_turn"}"#) }
            default: await reply(id, "{}")
            }
        }
        let vm = ConversationViewModel(
            conversationID  : chat,
            source          : source,
            workspace       : NoopWorkspaceOpening(),
            acpRegistry     : ProviderRegistry(
                profiles         : [.antigravity: ProviderProfile(provider: .antigravity, bridge: .acp, executable: "agy")],
                permissionHandler: bridge,
                profileStore     : ProviderProfileStore(fileURL: nil),
                mcpStore         : MCPServerStore(fileURL: nil),
                clientFactory    : { profile, handler, _ in
                    ACPClient(provider: profile.provider, transport: transport, permissionHandler: handler)
                }
            ),
            permissionBridge: bridge,
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
        )
        vm.workingDirectoryProvider = { _ in folder }
        vm.takePermissionRequests()
        vm.composer.selectModel(ModelSelection(provider: .antigravity, model: ""))
        vm.composer.draft = "Go"
        vm.sendOrQueue()

        let card = try #require(await cards(1, of: chat, pending: true, in: source).first)
        #expect(card.promptText == "Which color?")
        vm.transcript.onInteractionAction?(.submitQuestion(interactionID: card.id, optionIDs: [], otherText: "Green"))
        #expect(await waitUntil { vm.runningConversationIDs.isEmpty })
        let result = await transport.sentMessages().first { $0["method"] == nil && $0["id"]?.intValue == 77 }?["result"]
        #expect(result == .object(["action": .string("accept"), "content": .object(["q_custom": .string("Green")])]))
        #expect(await cards(1, of: chat, pending: false, in: source).first?.outcomeSummary == "Green")
    }
}
#endif
