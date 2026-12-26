#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// Two threads answered side by side by one agent, with the sidebar wired as `ShellView` wires it.
extension ConversationTurnIsolationTests {

    struct Pair {
        let vm      : ConversationViewModel
        let sidebar : SidebarViewModel
        let bridge  : ProviderPermissionBridge
        let source  : InMemoryConversationSource
        let client  : ScriptedFakeProviderClient
        let gateA   : AsyncGate
        let gateB   : AsyncGate
        let folder  : URL
        let threadA : UUID
        let threadB : UUID
    }

    /// Starts a turn in A, switches to B and starts another; both wait on their gate. A is `sess`, B `sess-2`.
    func makePair(startingB: Bool = true) async throws -> Pair {
        let folder = try makeTempDir()
        let gateA  = AsyncGate()
        let gateB  = AsyncGate()
        let client = ScriptedFakeProviderClient(
            provider     : .codex,
            sessionID    : "sess",
            promptHandler: { sessionID, blocks in
                if blocks.first == .text("A") { await gateA.enterAndWait() }
                if blocks.first == .text("B") { await gateB.enterAndWait() }
                return blocks.first == .text("fail")
                    ? .failure(.rpcError(code: -1, message: "No"))
                    : .success("end_turn")
            }
        )
        let bridge = ProviderPermissionBridge()
        let source = InMemoryConversationSource()
        let threadA = UUID()
        let vm = ConversationViewModel(
            conversationID  : threadA,
            source          : source,
            workspace       : NoopWorkspaceOpening(),
            acpRegistry     : ProviderRegistry(
                profiles         : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                permissionHandler: bridge,
                profileStore     : ProviderProfileStore(fileURL: nil),
                mcpStore         : MCPServerStore(fileURL: nil),
                clientFactory    : { _, _, _ in client }
            ),
            permissionBridge: bridge,
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
        )
        vm.workingDirectoryProvider = { _ in folder }
        vm.takePermissionRequests()

        let sidebar = SidebarViewModel()
        let project = sidebar.addProject(name: "App")
        let threadB = sidebar.createThread(in: project.id, title: "B").id
        sidebar.createThread(id: threadA, in: project.id, title: "A")
        vm.onTurnStarted  = { sidebar.updateStatus(.working, for: $0, provider: $1) }
        vm.onTurnFinished = { sidebar.updateStatus(.finished, for: $0) }
        vm.onAnswered     = { sidebar.noteReply(in: $0) }
        vm.onTurnFailed   = { sidebar.updateStatus(.error, for: $0.conversationID) }
        vm.onAwaitingChange = { [weak vm] id, isAwaiting in
            if isAwaiting {
                sidebar.updateStatus(.waiting, for: id)
            } else if vm?.isAnswering(in: id) == true {
                sidebar.updateStatus(.working, for: id)
            }
        }

        vm.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .medium))
        vm.composer.draft = "A"
        vm.sendOrQueue()
        await gateA.waitUntilEntered()

        sidebar.selectThread(threadB)
        vm.openConversation(threadB)
        if startingB {
            vm.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .medium))
            vm.composer.draft = "B"
            vm.sendOrQueue()
            await gateB.waitUntilEntered()
        }

        return Pair(
            vm     : vm,
            sidebar: sidebar,
            bridge : bridge,
            source : source,
            client : client,
            gateA  : gateA,
            gateB  : gateB,
            folder : folder,
            threadA: threadA,
            threadB: threadB
        )
    }

    func status(_ id: UUID, in sidebar: SidebarViewModel) -> SidebarThreadStatus? {
        sidebar.projects.flatMap(\.threads).first { $0.id == id }?.status
    }

    func show(_ id: UUID, _ pair: Pair) {
        pair.sidebar.selectThread(id)
        pair.vm.openConversation(id)
    }

    func finish(_ pair: Pair) async {
        await pair.gateA.release()
        await pair.gateB.release()
        #expect(await waitUntil { pair.vm.runningConversationIDs.isEmpty })
        try? FileManager.default.removeItem(at: pair.folder)
    }

    @Test("A turn left behind streams into its own thread and is found again, live")
    func backgroundTurnIsRestoredOnReturn() async throws {
        let pair = try await makePair(startingB: false)
        let vm   = pair.vm

        #expect(vm.composer.isAnswering == false)
        #expect(vm.composer.outgoing.isEmpty)
        #expect(vm.pendingPermission == nil)
        #expect(vm.isAnswering(in: pair.threadA))
        #expect(status(pair.threadA, in: pair.sidebar) == .working)

        await pair.client.emit(.agentMessageChunk(sessionID: "sess", text: "still here"))
        var streamed = false
        for _ in 0 ..< 200 where !streamed {
            try await Task.sleep(for: .milliseconds(10))
            streamed = await pair.source.exportState().messages[pair.threadA]?.last?.text == "still here"
        }
        #expect(streamed)
        #expect(await pair.source.exportState().messages[pair.threadB] == nil)

        show(pair.threadA, pair)
        #expect(vm.composer.isAnswering)
        await vm.transcript.settle()
        #expect(vm.transcript.runningTurn != nil)

        await finish(pair)
        #expect(vm.composer.isAnswering == false)
    }

    @Test("An answer that ends off screen marks its row finished and sends one reflection across it")
    func backgroundAnswerFlashesItsRow() async throws {
        let pair = try await makePair()

        await pair.gateA.release()
        #expect(await waitUntil { status(pair.threadA, in: pair.sidebar) == .finished })
        #expect(pair.sidebar.replies == [pair.threadA: 1])
        #expect(status(pair.threadB, in: pair.sidebar) == .working)
        #expect(pair.vm.composer.isAnswering)

        await finish(pair)
        #expect(pair.sidebar.replies == [pair.threadA: 1])
    }

    @Test("A failure off screen ends in an error, not in a spinner")
    func backgroundFailureMarksItsRow() async throws {
        let pair = try await makePair()
        show(pair.threadA, pair)
        pair.vm.composer.draft = "fail"
        _ = pair.vm.composer.enqueueCurrentDraft()
        show(pair.threadB, pair)

        await pair.gateA.release()
        #expect(await waitUntil { status(pair.threadA, in: pair.sidebar) == .error })
        #expect(!pair.vm.isAnswering(in: pair.threadA))
        #expect(pair.vm.composer.isAnswering)

        await finish(pair)
    }

    @Test("Each thread asks for permission on its own, and one does not cancel the other")
    func permissionsStayWithTheirThread() async throws {
        let pair = try await makePair()
        let vm   = pair.vm
        let options = [ProviderPermissionOption(optionID: "yes", name: "Allow", kind: .allowOnce)]
        func ask(_ sessionID: String, _ requestID: Int) -> Task<String?, Never> {
            let request = ProviderPermissionRequest(
                requestID: .int(requestID),
                sessionID: sessionID,
                toolCall : nil,
                options  : options,
                provider : .codex
            )
            return Task { await pair.bridge.chooseOption(for: request) }
        }

        let answerA = ask("sess", 1)
        #expect(await waitUntil { status(pair.threadA, in: pair.sidebar) == .waiting })
        #expect(vm.pendingPermission == nil)
        #expect(!vm.composer.isAwaitingPermission)

        let answerB = ask("sess-2", 1)
        #expect(await waitUntil { vm.composer.isAwaitingPermission })
        #expect(vm.pendingPermission?.sessionID == "sess-2")

        show(pair.threadA, pair)
        #expect(vm.composer.isAwaitingPermission)
        #expect(vm.pendingPermission?.sessionID == "sess")

        vm.respondToPermission(optionID: "yes")
        #expect(await answerA.value == "yes")
        #expect(!vm.composer.isAwaitingPermission)
        #expect(status(pair.threadA, in: pair.sidebar) == .working)
        #expect(status(pair.threadB, in: pair.sidebar) == .waiting)

        show(pair.threadB, pair)
        #expect(vm.composer.isAwaitingPermission)
        vm.stop()
        #expect(await answerB.value == nil)

        await finish(pair)
    }

    @Test("Stop ends the turn on screen and leaves the other to finish")
    func stopCancelsOnlyItsThread() async throws {
        let pair = try await makePair()
        var measured: [UUID] = []
        pair.vm.onTurnMeasured = { turn, _ in measured.append(turn.conversationID) }

        show(pair.threadA, pair)
        pair.vm.stop()
        #expect(!pair.vm.composer.isAnswering)
        #expect(pair.vm.isAnswering(in: pair.threadB))

        await finish(pair)
        #expect(await pair.client.stats().cancelled == ["sess"])
        #expect(measured == [pair.threadA, pair.threadB])
        let events = await pair.source.exportState().events
        #expect(events[pair.threadB]?.map(\.type).contains(.executionCompleted) == true)
        #expect(events[pair.threadB]?.map(\.type).contains(.executionStopped) == false)
    }

    @Test("Half an answer is marked as interrupted, whether the turn is stopped or fails", arguments: [true, false])
    func marksHalfAnAnswer(stops: Bool) async throws {
        let folder = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let gate   = AsyncGate()
        let client = ScriptedFakeProviderClient(
            provider     : .codex,
            promptHandler: { _, _ in
                await gate.enterAndWait()
                return .failure(.transportFailed("Gone"))
            }
        )
        let source = InMemoryConversationSource()
        let vm     = ConversationViewModel(
            conversationID  : UUID(),
            source          : source,
            workspace       : NoopWorkspaceOpening(),
            acpRegistry     : ProviderRegistry(
                profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                clientFactory: { _, _, _ in client }
            ),
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
        )
        vm.workingDirectoryProvider = { _ in folder }
        vm.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .medium))
        vm.composer.draft = "Go"
        vm.sendOrQueue()
        await gate.waitUntilEntered()
        await client.emit(.agentMessageChunk(sessionID: "sess-1", text: "Half an"))
        func answer() async -> MessageSnapshot? {
            await source.exportState().messages[vm.conversationID]?.last { !$0.isFromPerson }
        }
        for _ in 0..<300 where await answer() == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(await answer()?.delivery == .responding)

        if stops { vm.stop() }
        await gate.release()
        #expect(await waitUntil { vm.runningConversationIDs.isEmpty })
        for _ in 0..<300 where await answer()?.delivery == .responding { try await Task.sleep(for: .milliseconds(10)) }
        #expect(await answer()?.delivery == .interrupted)
        #expect(await answer()?.text == "Half an")
    }

    @Test("A second model on the same bridge takes no request from the first, and cancels none as it goes")
    func bridgeHasOneOwner() async throws {
        let pair = try await makePair()
        let request = ProviderPermissionRequest(
            requestID: 1,
            sessionID: "sess-2",
            toolCall : nil,
            options  : [ProviderPermissionOption(optionID: "yes", name: "Allow", kind: .allowOnce)],
            provider : .codex
        )
        func makeOther() -> ConversationViewModel {
            ConversationViewModel(
                conversationID  : UUID(),
                source          : InMemoryConversationSource(),
                workspace       : NoopWorkspaceOpening(),
                permissionBridge: pair.bridge,
                permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
            )
        }
        var other: ConversationViewModel? = makeOther()
        let answer = Task { await pair.bridge.chooseOption(for: request) }
        #expect(await waitUntil { pair.vm.pendingPermission != nil })
        #expect(other?.pendingPermission == nil)
        weak let gone = other
        other = nil
        #expect(gone == nil)
        #expect(pair.bridge.isPending(request))

        pair.vm.respondToPermission(optionID: "yes")
        #expect(await answer.value == "yes")
        await finish(pair)
    }

    @Test("Steered then queued messages leave from their own thread while another is on screen")
    func backgroundQueueDrainsInItsThread() async throws {
        let pair = try await makePair()
        let vm   = pair.vm
        show(pair.threadA, pair)
        vm.composer.draft = "A queued"
        _ = vm.composer.enqueueCurrentDraft()
        vm.composer.draft = "A steered"
        vm.steer()
        show(pair.threadB, pair)
        #expect(vm.composer.outgoing.isEmpty)
        vm.composer.draft = "B queued"
        let queuedB = try #require(vm.composer.enqueueCurrentDraft())

        await pair.gateA.release()
        #expect(await waitUntil { !vm.isAnswering(in: pair.threadA) })
        #expect(vm.composer.queue == [queuedB])
        #expect(vm.composer.waitingSteered.isEmpty)
        #expect(await pair.client.stats().prompts.map(\.text) == ["A", "B", "A steered", "A queued"])
        #expect(await pair.client.stats().prompts.filter { $0.sessionID == "sess" }.count == 3)

        await finish(pair)
    }

    @Test("Discarding a running thread stops its agent and keeps nothing of it")
    func discardingAThreadFreesItsRun() async throws {
        let pair = try await makePair()
        var finished: [UUID] = []
        pair.vm.onTurnFinished = { finished.append($0) }

        pair.vm.discardConversation(pair.threadA)
        #expect(pair.vm.runningConversationIDs == [pair.threadB])
        #expect(pair.vm.draft(for: pair.threadA) == nil)

        await finish(pair)
        #expect(await pair.client.stats().cancelled == ["sess"])
        #expect(finished == [pair.threadB])
    }

    @Test("Deleting a running thread leaves nothing of it in the sidebar or in what is saved")
    func deletingAThreadLeavesNothing() async throws {
        let pair = try await makePair()
        #expect(await pair.source.exportState().messages[pair.threadA] != nil)
        pair.sidebar.noteReply(in: pair.threadA)

        // As `ShellView` does it.
        pair.vm.discardConversation(pair.threadA)
        pair.sidebar.removeThread(pair.threadA)
        await pair.source.removeConversation(pair.threadA)
        // The stopped turn has a last word.
        _ = await pair.source.appendEvent(in: pair.threadA, type: .executionStopped, summary: "Stopped")
        await finish(pair)

        #expect(await pair.client.stats().cancelled == ["sess"])
        #expect(pair.sidebar.exportSnapshotParts().threads.map(\.id) == [pair.threadB])
        #expect(pair.sidebar.replies[pair.threadA] == nil)
        let saved = await pair.source.exportState()
        #expect(Set(saved.messages.keys) == [pair.threadB])
        #expect(Set(saved.events.keys) == [pair.threadB])
        #expect(pair.vm.snapshotDrafts()[pair.threadA] == nil)
        #expect(!pair.vm.snapshotSessionBindings().contains { $0.conversationID == pair.threadA })
    }

    @Test("Two turns that connect at once share one client")
    func concurrentConnectsShareOneClient() async throws {
        let registry = ProviderRegistry(
            profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : MCPServerStore(fileURL: nil),
            clientFactory: { _, _, _ in ScriptedFakeProviderClient(provider: .codex) }
        )
        async let first  = registry.connect(provider: .codex)
        async let second = registry.connect(provider: .codex)
        let clients = try await [first, second]
        #expect(clients[0] as AnyObject === clients[1] as AnyObject)
    }
}
#endif
