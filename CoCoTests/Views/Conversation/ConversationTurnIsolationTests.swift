#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import CoCo

@MainActor
struct ConversationTurnIsolationTests {

    final class NoopWorkspaceOpening: WorkspaceOpening {
        @discardableResult
        func open(_ url: URL) -> Bool { true }
        func icon(forFile path: String) -> NSImage { NSImage() }
        var reducesMotion: Bool { true }
    }

    actor ScriptedFakeProviderClient: ProviderClientProtocol {

        let provider: ModelProvider
        let updates : AsyncStream<ProviderSessionUpdate>

        private let continuation   : AsyncStream<ProviderSessionUpdate>.Continuation
        private var state          : ProviderConnectionState = .disconnected
        private var nextSessionID  : String
        private var remoteIDBySess : [String: String]
        private var promptHandler  : @Sendable (String, [ProviderContentBlock]) async -> Result<String, ProviderError>
        private var cancelHandler  : @Sendable (String) async -> Void
        private var newSessionCount: Int = 0
        private(set) var givenServers: [MCPServerConfig] = []
        private var sessionError   : ProviderError?
        private var cancelledIDs   : [String] = []
        private var promptCalls    : [(sessionID: String, text: String)] = []

        init(
            provider      : ModelProvider,
            sessionID     : String = "sess-1",
            remoteID      : String? = nil,
            promptHandler : (@Sendable (String, [ProviderContentBlock]) async -> Result<String, ProviderError>)? = nil,
            cancelHandler : (@Sendable (String) async -> Void)? = nil
        ) {
            self.provider       = provider
            self.nextSessionID  = sessionID
            self.remoteIDBySess = remoteID.map { [sessionID: $0] } ?? [:]
            self.promptHandler  = promptHandler ?? { _, _ in .success("end_turn") }
            self.cancelHandler  = cancelHandler ?? { _ in }

            var captured: AsyncStream<ProviderSessionUpdate>.Continuation?
            self.updates = AsyncStream<ProviderSessionUpdate> { continuation in
                captured = continuation
            }
            self.continuation = captured!
        }

        func connectionState() async -> ProviderConnectionState { state }

        func connect() async throws(ProviderError) {
            state = .ready(
                agentName   : "Fake-\(provider.rawValue)",
                capabilities: ProviderCapabilities(loadSession: false)
            )
        }

        func disconnect() async {
            state = .disconnected
            continuation.finish()
        }

        func newSession(
            cwd       : String,
            mcpServers: [MCPServerConfig]
        ) async throws(ProviderError) -> String {
            if let sessionError { throw sessionError }
            newSessionCount += 1
            givenServers = mcpServers
            return newSessionCount == 1 ? nextSessionID : "\(nextSessionID)-\(newSessionCount)"
        }

        func failNewSessions(with error: ProviderError?) {
            sessionError = error
        }

        func remoteSessionID(for sessionID: String) async -> String? {
            remoteIDBySess[sessionID]
        }

        func lastTurnUsage(for sessionID: String) async -> TurnUsage? {
            TurnUsage(outputTokens: 7)
        }

        func prompt(
            sessionID: String,
            blocks   : [ProviderContentBlock]
        ) async throws(ProviderError) -> String {
            let text = blocks.compactMap { block -> String? in
                if case .text(let value) = block { value } else { nil }
            }.joined()
            promptCalls.append((sessionID, text))
            let result = await promptHandler(sessionID, blocks)
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: (try? result.get()) ?? "error"))
            return try result.get()
        }

        func cancel(sessionID: String) async throws(ProviderError) {
            cancelledIDs.append(sessionID)
            await cancelHandler(sessionID)
        }

        func respondToPermission(requestID: ACPRequestID, optionID: String?) async throws(ProviderError) {}

        func emit(_ update: ProviderSessionUpdate) {
            continuation.yield(update)
        }

        func stats() -> (newSessions: Int, cancelled: [String], prompts: [(sessionID: String, text: String)]) {
            (newSessionCount, cancelledIDs, promptCalls)
        }
    }

    actor AsyncGate {
        private var entered = false
        private var enterWaiters: [CheckedContinuation<Void, Never>] = []
        private var released = false
        private var releaseWaiters: [CheckedContinuation<Void, Never>] = []

        func waitUntilEntered() async {
            if entered { return }
            await withCheckedContinuation { continuation in
                enterWaiters.append(continuation)
            }
        }

        func enterAndWait() async {
            entered = true
            let waiters = enterWaiters
            enterWaiters.removeAll()
            for waiter in waiters { waiter.resume() }

            if released { return }
            await withCheckedContinuation { continuation in
                releaseWaiters.append(continuation)
            }
        }

        func release() {
            released = true
            let waiters = releaseWaiters
            releaseWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }
    }

    func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-turn-isolation-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func waitUntil(
        timeout: Duration = .seconds(3),
        _ predicate: @escaping @MainActor () -> Bool
    ) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if predicate() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return predicate()
    }

    @Test("Switching threads isolates queue and waitingSteered arrays and clears live model state")
    func isolatesQueuesAndResetsLiveModelState() {
        let threadA = UUID()
        let threadB = UUID()
        let vm = ConversationViewModel(
            conversationID: threadA,
            source        : InMemoryConversationSource(),
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profileStore: ProviderProfileStore(fileURL: nil),
                mcpStore    : MCPServerStore(fileURL: nil)
            )
        )

        var draftChangedCalls = 0
        vm.composer.onDraftChanged = {
            draftChangedCalls += 1
        }

        vm.composer.isAnswering = true
        vm.composer.draft = "Q1"
        let q1 = vm.composer.enqueueCurrentDraft()
        vm.composer.draft = "Q2"
        let q2 = vm.composer.enqueueCurrentDraft()

        vm.composer.draft = "S1"
        let s1 = vm.composer.steerCurrentDraft()
        vm.composer.draft = "S2"
        let s2 = vm.composer.steerCurrentDraft()

        vm.composer.activeSessionSelection = ModelSelection(provider: .codex, model: "live", effort: .high)
        vm.composer.catalogueErrorByProvider[.codex] = "Rejected"
        vm.composer.waitingProviders.insert(.codex)
        vm.composer.applyLiveSessionOptions(
            ProviderSessionOptions(
                modelID: "live",
                availableModels: [ModelInfo(id: "live", title: "Live", efforts: [.high])],
                advertisesDynamicOptions: true
            ),
            for: .codex
        )
        vm.composer.catalogueErrorByProvider[.codex] = "Rejected"

        #expect(draftChangedCalls == 4)

        // Switching to thread B must NOT fire onDraftChanged from applyDraft restoration
        let countBeforeSwitch = draftChangedCalls
        vm.openConversation(threadB)
        #expect(draftChangedCalls == countBeforeSwitch)

        #expect(vm.composer.queue.isEmpty)
        #expect(vm.composer.waitingSteered.isEmpty)
        #expect(vm.composer.liveOptionsByProvider.isEmpty)
        #expect(vm.composer.waitingProviders.isEmpty)
        #expect(vm.composer.catalogueErrorByProvider.isEmpty)
        #expect(vm.composer.activeSessionSelection == nil)

        // Add distinct queue item to thread B
        vm.composer.isAnswering = true
        vm.composer.draft = "B-Q1"
        let bq1 = vm.composer.enqueueCurrentDraft()
        #expect(draftChangedCalls == countBeforeSwitch + 1)

        // Switch back to thread A: queues restored, no onDraftChanged from applyDraft
        let countBeforeReturn = draftChangedCalls
        vm.openConversation(threadA)
        #expect(draftChangedCalls == countBeforeReturn)
        #expect(vm.composer.queue == [q1!, q2!])
        #expect(vm.composer.waitingSteered == [s1!, s2!])

        // Edit and drop fire onDraftChanged
        vm.composer.editOutgoing(id: q1!.id)
        #expect(vm.composer.draft == "Q1")
        #expect(vm.composer.queue == [q2!])
        #expect(draftChangedCalls == countBeforeReturn + 1)

        vm.composer.dropOutgoing(id: s1!.id)
        #expect(vm.composer.waitingSteered == [s2!])
        #expect(draftChangedCalls == countBeforeReturn + 2)

        _ = vm.composer.takeFirstQueued()
        #expect(draftChangedCalls == countBeforeReturn + 3)

        vm.openConversation(threadB)
        #expect(vm.composer.queue == [bq1!])
        #expect(vm.composer.waitingSteered.isEmpty)
    }

    @Test("Switching threads leaves the turn running; it ends in its own thread and takes its own queue")
    func switchingThreadsKeepsTheTurnRunning() async throws {
        let workspaceDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let threadA = UUID()
        let threadB = UUID()
        let promptGate = AsyncGate()
        let originalClient = ScriptedFakeProviderClient(
            provider     : .codex,
            sessionID    : "sess-a",
            remoteID     : "remote-a",
            promptHandler: { _, _ in
                await promptGate.enterAndWait()
                return .success("end_turn")
            }
        )
        let registry = ProviderRegistry(
            profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : MCPServerStore(fileURL: nil),
            clientFactory: { _, _, _ in originalClient }
        )
        let source = InMemoryConversationSource()
        let vm = ConversationViewModel(
            conversationID: threadA,
            source        : source,
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : registry
        )
        vm.workingDirectoryProvider = { _ in workspaceDir }

        var finishedIDs: [UUID] = []
        vm.onTurnFinished = { id in
            finishedIDs.append(id)
        }

        vm.composer.draft = "Start turn in A"
        vm.sendOrQueue()
        let entered = await waitUntil { vm.composer.isAnswering }
        #expect(entered)
        await promptGate.waitUntilEntered()

        // Enqueue a follow-up in A before switching
        vm.composer.draft = "Queued in A"
        let queuedA = try #require(vm.composer.enqueueCurrentDraft())

        vm.openConversation(threadB)
        #expect(vm.conversationID == threadB)
        #expect(vm.composer.isAnswering == false)
        #expect(vm.composer.queue.isEmpty)
        #expect(vm.draft(for: threadA)?.queue == [queuedA])
        #expect(finishedIDs.isEmpty)

        await promptGate.release()
        #expect(await waitUntil { finishedIDs == [threadA, threadA] })

        let stats = await originalClient.stats()
        #expect(stats.cancelled.isEmpty)
        #expect(stats.prompts.map(\.text) == ["Start turn in A", "Queued in A"])

        #expect(vm.conversationID == threadB)
        #expect(vm.composer.isAnswering == false)
        #expect(vm.draft(for: threadA)?.queue == nil)
        let state = await source.exportState()
        #expect(state.messages[threadB] == nil)
        #expect(state.messages[threadA]?.map(\.text) == ["Start turn in A", "Queued in A"])
    }

    @Test("Send now still goes out in its own thread if switched during the cancel")
    func sendNowFollowsItsThreadAcrossASwitch() async throws {
        let workspaceDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let threadA = UUID()
        let threadB = UUID()
        let promptGate = AsyncGate()
        let cancelGate = AsyncGate()
        let client = ScriptedFakeProviderClient(
            provider     : .codex,
            sessionID    : "sess-sn",
            promptHandler: { _, _ in
                await promptGate.enterAndWait()
                return .success("end_turn")
            },
            cancelHandler: { _ in
                await cancelGate.enterAndWait()
            }
        )
        let registry = ProviderRegistry(
            profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : MCPServerStore(fileURL: nil),
            clientFactory: { _, _, _ in client }
        )
        let vm = ConversationViewModel(
            conversationID: threadA,
            source        : InMemoryConversationSource(),
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : registry
        )
        vm.workingDirectoryProvider = { _ in workspaceDir }

        vm.composer.draft = "First in A"
        vm.sendOrQueue()
        await promptGate.waitUntilEntered()

        vm.composer.draft = "Urgent queued"
        let urgent = try #require(vm.composer.enqueueCurrentDraft())

        // Trigger Send now; cancel pauses on cancelGate
        vm.sendNow(urgent.id)
        await cancelGate.waitUntilEntered()

        // Switch to thread B mid-transition
        vm.openConversation(threadB)
        #expect(vm.conversationID == threadB)

        // Release both gates
        await cancelGate.release()
        await promptGate.release()
        try? await Task.sleep(for: .milliseconds(80))

        // The urgent item left from thread A, and nothing of it reached thread B
        #expect(vm.draft(for: threadA)?.queue == nil)
        #expect(vm.composer.queue.isEmpty)
        #expect(vm.composer.isAnswering == false)
        let stats = await client.stats()
        #expect(stats.prompts.map(\.text) == ["First in A", "Urgent queued"])
    }

    @Test("Failure never auto-pops queued or steered items")
    func failureDoesNotAutoPopQueues() async throws {
        let workspaceDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let threadA = UUID()
        let promptGate = AsyncGate()
        let client = ScriptedFakeProviderClient(
            provider     : .codex,
            sessionID    : "sess-fail",
            promptHandler: { _, _ in
                await promptGate.enterAndWait()
                return .failure(.rpcError(code: -1, message: "Boom"))
            }
        )
        let registry = ProviderRegistry(
            profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : MCPServerStore(fileURL: nil),
            clientFactory: { _, _, _ in client }
        )
        let vm = ConversationViewModel(
            conversationID: threadA,
            source        : InMemoryConversationSource(),
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : registry
        )
        vm.workingDirectoryProvider = { _ in workspaceDir }

        var failed = false
        vm.onTurnFailed = { _ in failed = true }

        vm.composer.draft = "Failing prompt"
        vm.sendOrQueue()
        await promptGate.waitUntilEntered()

        vm.composer.draft = "Do not auto-pop queued"
        let queued = try #require(vm.composer.enqueueCurrentDraft())
        vm.composer.draft = "Do not auto-pop steered"
        let steered = try #require(vm.composer.steerCurrentDraft())

        await promptGate.release()
        let didFail = await waitUntil { failed }
        #expect(didFail)
        #expect(vm.composer.isAnswering == false)
        #expect(vm.composer.queue == [queued])
        #expect(vm.composer.waitingSteered == [steered])
    }

    @Test("Workspace validation runs before every session reuse and blocks missing folders")
    func workspaceValidationRunsOnEveryReuse() async throws {
        let workspaceDir = try makeTempDir()
        let threadA = UUID()
        let client = ScriptedFakeProviderClient(
            provider : .codex,
            sessionID: "sess-ws",
            remoteID : "remote-ws"
        )
        let registry = ProviderRegistry(
            profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : MCPServerStore(fileURL: nil),
            clientFactory: { _, _, _ in client }
        )
        let vm = ConversationViewModel(
            conversationID: threadA,
            source        : InMemoryConversationSource(),
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : registry
        )
        vm.workingDirectoryProvider = { _ in workspaceDir }

        var finishCount = 0
        var failCount = 0
        vm.onTurnFinished = { _ in finishCount += 1 }
        vm.onTurnFailed = { _ in failCount += 1 }

        vm.composer.draft = "Turn 1"
        vm.sendOrQueue()
        #expect(await waitUntil { finishCount == 1 })

        // Delete the workspace folder before turn 2
        try FileManager.default.removeItem(at: workspaceDir)

        vm.composer.draft = "Turn 2"
        vm.sendOrQueue()
        #expect(await waitUntil { failCount == 1 })

        let stats = await client.stats()
        #expect(stats.prompts.count == 1) // Second prompt never executed on stale session
    }

    @Test("Identical session IDs from different providers do not collide in adapter routing")
    func isolatesIdenticalSessionIDsAcrossProviders() async throws {
        let workspaceDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let threadA = UUID()
        let codexGate = AsyncGate()
        let codexClient = ScriptedFakeProviderClient(
            provider     : .codex,
            sessionID    : "shared-sess",
            remoteID     : "remote-codex",
            promptHandler: { _, _ in
                await codexGate.enterAndWait()
                return .success("end_turn")
            }
        )
        let claudeClient = ScriptedFakeProviderClient(
            provider : .claudeCode,
            sessionID: "shared-sess",
            remoteID : "remote-claude"
        )
        let registry = ProviderRegistry(
            profiles: [
                .codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex"),
                .claudeCode: ProviderProfile(provider: .claudeCode, bridge: .acp, executable: "claude"),
            ],
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : MCPServerStore(fileURL: nil),
            clientFactory: { profile, _, _ in
                profile.provider == .codex ? codexClient : claudeClient
            }
        )
        let source = InMemoryConversationSource()
        let vm = ConversationViewModel(
            conversationID: threadA,
            source        : source,
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : registry
        )
        vm.workingDirectoryProvider = { _ in workspaceDir }

        var finishCount = 0
        vm.onTurnFinished = { _ in finishCount += 1 }

        // Start codex turn (same session ID "shared-sess")
        vm.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .medium))
        vm.composer.draft = "Codex msg"
        vm.sendOrQueue()
        await codexGate.waitUntilEntered()
        await codexClient.emit(.agentMessageChunk(sessionID: "shared-sess", text: "from-codex"))

        // Switch thread, start claude turn with identical session ID "shared-sess"
        let threadB = UUID()
        vm.openConversation(threadB)
        vm.composer.selectModel(ModelSelection(provider: .claudeCode, model: "claude-opus-4-6", effort: .high))
        vm.composer.draft = "Claude msg"
        vm.sendOrQueue()
        #expect(await waitUntil { finishCount == 1 }) // threadB finished, threadA still runs

        // A later chunk from codex with the same sessionID must NOT land in thread B
        await codexClient.emit(.agentMessageChunk(sessionID: "shared-sess", text: "LATE-CODEX"))
        try? await Task.sleep(for: .milliseconds(50))
        await codexGate.release()
        #expect(await waitUntil { finishCount == 2 })

        let state = await source.exportState()
        let threadBTexts = (state.messages[threadB] ?? []).map(\.text)
        #expect(!threadBTexts.contains { $0.contains("LATE-CODEX") })
        #expect(!threadBTexts.contains { $0.contains("from-codex") })
        #expect(state.messages[threadA]?.contains { $0.text.contains("LATE-CODEX") } == true)
    }

    @Test("restoreSessionBindings stores candidates only and does not promote persisted IDs into live sessions")
    func restoreSessionBindingsDoesNotPromoteLiveSession() async throws {
        let workspaceDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let threadA = UUID()
        let client = ScriptedFakeProviderClient(
            provider : .codex,
            sessionID: "fresh-live-sess",
            remoteID : "fresh-remote-sess"
        )
        let registry = ProviderRegistry(
            profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
            profileStore : ProviderProfileStore(fileURL: nil),
            mcpStore     : MCPServerStore(fileURL: nil),
            clientFactory: { _, _, _ in client }
        )
        let vm = ConversationViewModel(
            conversationID: threadA,
            source        : InMemoryConversationSource(),
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : registry
        )
        vm.workingDirectoryProvider = { _ in workspaceDir }

        let candidate = PersistedConversationSnapshot.SessionBinding(
            conversationID: threadA,
            provider      : .codex,
            sessionID     : "persisted-old-sess",
            profilePath   : "codex",
            cwd           : workspaceDir.standardizedFileURL.path
        )
        vm.restoreSessionBindings([candidate])
        #expect(vm.snapshotSessionBindings() == [candidate])

        var finished = false
        vm.onTurnFinished = { _ in finished = true }

        vm.composer.draft = "Hello"
        vm.sendOrQueue()
        #expect(await waitUntil { finished })

        let stats = await client.stats()
        // Must have called newSession instead of blindly reusing "persisted-old-sess"
        #expect(stats.newSessions == 1)
        #expect(stats.prompts.first?.sessionID == "fresh-live-sess")
        #expect(vm.snapshotSessionBindings().first?.sessionID == "fresh-remote-sess")
    }

    @Test("attach resolves file metadata off MainActor and delivers to originating thread after switch")
    func attachDeliversToOriginatingThread() async throws {
        let workspaceDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let fileURL = workspaceDir.appendingPathComponent("note.txt")
        try Data("hello world".utf8).write(to: fileURL)

        let threadA = UUID()
        let threadB = UUID()
        let vm = ConversationViewModel(
            conversationID: threadA,
            source        : InMemoryConversationSource(),
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profileStore: ProviderProfileStore(fileURL: nil),
                mcpStore    : MCPServerStore(fileURL: nil)
            )
        )

        vm.attach([.file(fileURL)])
        vm.openConversation(threadB)

        let delivered = await waitUntil {
            (vm.draft(for: threadA)?.attachments.count ?? 0) == 1
        }
        #expect(delivered)
        #expect(vm.composer.attachments.isEmpty)
        #expect(vm.draft(for: threadA)?.attachments.first?.name == "note.txt")
        #expect(vm.draft(for: threadA)?.attachments.first?.byteCount == 11)
    }

    @Test("Every turn that reaches its agent is measured once: finished, failed, or stopped without tokens")
    func measuresEachTurnOnce() async throws {
        let workspaceDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let gate   = AsyncGate()
        let client = ScriptedFakeProviderClient(provider: .codex, promptHandler: { _, blocks in
            switch blocks.first {
            case .text("fail"): return .failure(.rpcError(code: -1, message: "No"))
            case .text("wait"): await gate.enterAndWait()
            default:            break
            }
            return .success("end_turn")
        })
        let vm = ConversationViewModel(
            conversationID: UUID(),
            source        : InMemoryConversationSource(),
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                profileStore : ProviderProfileStore(fileURL: nil),
                mcpStore     : MCPServerStore(fileURL: nil),
                clientFactory: { _, _, _ in client }
            )
        )
        var measures: [TurnMeasure] = []
        vm.onTurnMeasured = { turn, measure in
            #expect(turn.provider == .codex)
            measures.append(measure)
        }
        func send(_ text: String) {
            vm.composer.draft = text
            vm.sendOrQueue()
        }

        // No folder: the agent never hears about it.
        send("nowhere")
        #expect(await waitUntil { !vm.composer.isAnswering })
        #expect(measures.isEmpty)

        vm.workingDirectoryProvider = { _ in workspaceDir }
        send("ok")
        #expect(await waitUntil { measures.count == 1 && !vm.composer.isAnswering })
        send("fail")
        #expect(await waitUntil { measures.count == 2 && !vm.composer.isAnswering })
        send("wait")
        await gate.waitUntilEntered()
        vm.stop()
        await gate.release()
        try? await Task.sleep(for: .milliseconds(80))

        #expect(measures.map(\.failed) == [false, true, false])
        #expect(measures.map { $0.usage?.outputTokens } == [7, 7, nil])
        #expect(measures.allSatisfy { $0.seconds >= 0 })
    }

    @Test("“Stopped” is written only once the agent is gone, and a message sent meanwhile waits its turn")
    func stoppedIsToldAfterTheAgentIsGone() async throws {
        let workspaceDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: workspaceDir) }

        let work   = AsyncGate()
        let ending = AsyncGate()
        let client = ScriptedFakeProviderClient(
            provider     : .codex,
            promptHandler: { _, blocks in
                if blocks.first == .text("long") { await work.enterAndWait() }
                return .success("end_turn")
            },
            cancelHandler: { _ in await ending.enterAndWait() }
        )
        let source         = InMemoryConversationSource()
        let conversationID = UUID()
        let vm = ConversationViewModel(
            conversationID: conversationID,
            source        : source,
            workspace     : NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                profileStore : ProviderProfileStore(fileURL: nil),
                mcpStore     : MCPServerStore(fileURL: nil),
                clientFactory: { _, _, _ in client }
            )
        )
        vm.workingDirectoryProvider = { _ in workspaceDir }
        var finished = 0
        vm.onTurnFinished = { _ in finished += 1 }

        vm.composer.draft = "long"
        vm.sendOrQueue()
        await work.waitUntilEntered()
        vm.stop()
        await ending.waitUntilEntered()
        vm.composer.draft = "next"
        vm.sendOrQueue()
        try await Task.sleep(for: .milliseconds(80))
        #expect(await client.stats().prompts.map(\.text) == ["long"])
        #expect(finished == 0)

        await ending.release()
        await work.release()
        #expect(await waitUntil { finished == 1 })
        #expect(await client.stats().prompts.map(\.text) == ["long", "next"])
    }
}
#endif
