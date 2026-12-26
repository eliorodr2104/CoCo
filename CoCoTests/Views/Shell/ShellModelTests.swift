#if os(macOS)
import Foundation
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Shell")
struct ShellModelTests {

    private typealias Client = ConversationTurnIsolationTests.ScriptedFakeProviderClient
    private typealias Gate   = ConversationTurnIsolationTests.AsyncGate

    private let folder: URL
    private let file  : URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-shell-\(UUID().uuidString)", isDirectory: true)
        file   = folder.appendingPathComponent("conversations.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func tidy() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// A launch of the app on this test's own files.
    private func launch(
        client  : Client = Client(provider: .codex),
        cliProxy: CLIProxyStore? = nil
    ) async -> ShellModel {
        let bridge = ProviderPermissionBridge()
        let model  = ShellModel(
            services: AppServices(
                permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
                permissionBridge : bridge,
                acpRegistry      : ProviderRegistry(
                    profiles         : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                    permissionHandler: bridge,
                    clientFactory    : { _, _, _ in client }
                ),
                preferencesStore : PreferencesStore(fileURL: nil),
                shortcutStore    : ShortcutBindingsStore(fileURL: nil),
                conversationStore: DurableConversationStore(storageURL: file),
                usageLedger      : UsageLedger(fileURL: nil),
                importedUsage    : UsageLedger(fileURL: nil),
                attachmentStore  : AttachmentStore(folder: folder.appendingPathComponent("Attachments")),
                cliProxy         : cliProxy ?? CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil)),
                stateURL         : nil
            )
        )
        await model.restore()
        return model
    }

    private func send(_ text: String, in model: ShellModel) {
        model.conversation.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .medium))
        model.conversation.composer.typedDraft = text
        model.conversation.sendOrQueue()
        model.openSelectedThread()
    }

    private func waitUntil(_ isTrue: () async -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(8)
        while ContinuousClock.now < deadline {
            if await isTrue() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return await isTrue()
    }

    private func saved() async -> PersistedConversationSnapshot {
        await DurableConversationStore(storageURL: file).load().snapshot
    }

    @Test("API profiles hide disabled providers, sync disabled models, and seed CLIProxyAPI Codex models")
    func offersVisibleProfilesAndModels() async throws {
        defer { tidy() }
        let server = StubServer(models: ["gpt-5-a", "gpt-5-b"])
        let store = CLIProxyStore(
            file: CLIProxyConfigurationFile(fileURL: nil),
            client: StubServer.client()
        )
        let model = await launch(cliProxy: store)
        await model.services.restoration?.value
        let proxy = try #require(model.services.apiProfiles.first { $0.kind == .cliProxy })
        try proxy.setBaseURL(server.address)
        proxy.setEnabled(true)
        model.services.appPreferences.modelVisibility.setProvider(.claudeCode, enabled: false)
        model.services.appPreferences.modelVisibility.setModel("gpt-5-b", for: .codex, enabled: false)
        await proxy.probe()
        model.offerAPIProfiles()

        #expect(!model.conversation.composer.offeredProviders.contains(.claudeCode))
        #expect(model.conversation.composer.disabledModelsByProvider[.codex] == ["gpt-5-b"])
        #expect(model.conversation.composer.catalogues[.codex]?.map(\.id) == ["gpt-5-a", "gpt-5-b"])
        #expect(model.conversation.composer.effectiveCatalogues[.codex]?.map(\.id) == ["gpt-5-a"])
        #expect(proxy.configuration.effectiveExportEnvKeyToCLIs)
    }

    @Test("An empty chat changes away from disabled selections, while a chat with messages keeps its selection")
    func switchesOnlyUnsentChats() async throws {
        defer { tidy() }
        let model = await launch()
        await model.services.restoration?.value
        model.conversation.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4"))
        model.services.appPreferences.modelVisibility.setProvider(.codex, enabled: false)
        model.offerAPIProfiles()
        #expect(model.conversation.composer.modelSelection.provider != .codex)

        model.services.appPreferences.modelVisibility.setProvider(.codex, enabled: true)
        model.services.appPreferences.modelVisibility.setModel("gpt-5.4", for: .codex, enabled: false)
        model.conversation.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4"))
        model.offerAPIProfiles()
        #expect(model.conversation.composer.modelSelection.model != "gpt-5.4")

        model.conversation.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4"))
        model.services.appPreferences.modelVisibility.setModel("gpt-5.4", for: .codex, enabled: true)
        model.conversation.transcript.isEmpty = false
        model.offerAPIProfiles()
        #expect(model.conversation.composer.modelSelection.provider == .codex)
        #expect(model.conversation.composer.modelSelection.model == "gpt-5.4")
    }

    @Test("With no history, or one that was unreadable, the first message shows at once and makes one thread", arguments: [false, true])
    func firstMessageShows(isCorrupt: Bool) async throws {
        defer { tidy() }
        if isCorrupt { try Data("{ half".utf8).write(to: file) }
        let gate  = Gate()
        let model = await launch(client: Client(provider: .codex, promptHandler: { _, _ in
            await gate.enterAndWait()
            return .success("end_turn")
        }))
        #expect(model.services.didRecoverConversationsFromFile == isCorrupt)
        await model.conversation.transcript.settle()
        #expect(model.conversation.transcript.shownConversationID == model.conversation.conversationID)
        let project = model.sidebar.addProject(from: folder)
        model.sidebar.draftProjectID = project.id

        send("Hello there", in: model)
        await gate.waitUntilEntered()
        await model.conversation.transcript.settle()
        #expect(!model.conversation.transcript.isEmpty)

        // Filing the same chat again selects it, and adds no row.
        model.conversation.onFirstMessage?(model.conversation.conversationID, "Hello there")
        #expect(model.sidebar.projects.flatMap(\.threads).map(\.id) == [model.conversation.conversationID])
        await gate.release()
        await model.prepareToQuit()
    }

    @Test("What is typed is saved after a pause, and found at the next launch")
    func typingIsSaved() async throws {
        defer { tidy() }
        let model = await launch()
        let id    = model.conversation.conversationID
        model.conversation.composer.typedDraft = "Half a thought"
        #expect(await waitUntil { await saved().typedDrafts[id]?.text == "Half a thought" })

        let next = await launch()
        #expect(next.conversation.composer.draft == "Half a thought")
        #expect(next.conversation.conversationID == id)
    }

    @Test("What is typed right before quitting is saved by quitting, and nothing is before the history is read")
    func quittingSaves() async throws {
        defer { tidy() }
        let model = await launch()
        model.conversation.composer.typedDraft = "Last words"
        await model.prepareToQuit()
        #expect(await launch().conversation.composer.draft == "Last words")

        let bytes  = try Data(contentsOf: file)
        let unread = ShellModel(
            services: AppServices(
                permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
                profileStore     : ProviderProfileStore(fileURL: nil),
                mcpStore         : MCPServerStore(fileURL: nil),
                preferencesStore : PreferencesStore(fileURL: nil),
                shortcutStore    : ShortcutBindingsStore(fileURL: nil),
                conversationStore: DurableConversationStore(storageURL: file),
                usageLedger      : UsageLedger(fileURL: nil),
                importedUsage    : UsageLedger(fileURL: nil),
                cliProxy         : CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil)),
                stateURL         : nil
            )
        )
        await unread.prepareToQuit()
        #expect(try Data(contentsOf: file) == bytes)
    }

    @Test("A turn goes on with its window closed, and a window opened again shows the same chat")
    func turnOutlivesItsWindow() async throws {
        defer { tidy() }
        let gate   = Gate()
        let client = Client(provider: .codex, promptHandler: { _, _ in
            await gate.enterAndWait()
            return .success("end_turn")
        })
        let model   = await launch(client: client)
        let project = model.sidebar.addProject(from: folder)
        model.sidebar.draftProjectID = project.id

        var window: NSWindow? = makeWindow(on: model)
        send("Long job", in: model)
        let id = model.conversation.conversationID
        await gate.waitUntilEntered()
        window?.close()
        window = nil

        await client.emit(.agentMessageChunk(sessionID: "sess-1", text: "The answer"))
        #expect(await waitUntil { await saved().messages.contains { $0.text == "The answer" } })

        // While the turn is still running, permission requests still belong to the one model across window reopen.
        let request = ProviderPermissionRequest(requestID: 7, sessionID: "sess-1", toolCall: nil, options: [], provider: .codex)
        let answer  = Task { await model.services.permissionBridge.chooseOption(for: request) }
        #expect(await waitUntil { model.conversation.pendingPermission != nil })
        let again = makeWindow(on: model)
        await model.restore()
        #expect(model.conversation.conversationID == id)
        again.close()
        #expect(model.services.permissionBridge.isPending(request))
        model.conversation.respondToPermission(optionID: nil)
        _ = await answer.value

        await gate.release()
        #expect(await waitUntil { model.sidebar.selectedContext?.thread.status == .finished })
        #expect(await waitUntil { await saved().messages.last?.delivery == .completed })
        await model.prepareToQuit()
    }

    private func makeWindow(on model: ShellModel) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask  : [.titled, .closable],
            backing    : .buffered,
            defer      : false
        )
        window.isReleasedWhenClosed  = false
        window.contentViewController = NSHostingController(rootView: ShellView(model: model))
        window.layoutIfNeeded()
        return window
    }

    @Test("A turn cut short by quitting comes back interrupted, not at work")
    func quittingMidTurn() async throws {
        defer { tidy() }
        let gate   = Gate()
        let client = Client(provider: .codex, promptHandler: { _, _ in
            await gate.enterAndWait()
            return .success("end_turn")
        })
        let model   = await launch(client: client)
        let project = model.sidebar.addProject(from: folder)
        model.sidebar.draftProjectID = project.id
        send("Long job", in: model)
        await gate.waitUntilEntered()
        await client.emit(.agentMessageChunk(sessionID: "sess-1", text: "Half"))
        #expect(await waitUntil { await saved().messages.contains { $0.text == "Half" } })
        await model.prepareToQuit()
        #expect(await client.connectionState() == .disconnected)

        let next = await launch()
        #expect(next.sidebar.selectedContext?.thread.status == .error)
        await next.prepareToQuit()
        #expect(await saved().messages.last?.delivery == .interrupted)
        await gate.release()
    }

    @Test("What is sent and what is answered date the chat, and an answer off screen is unread until it is opened, also after a relaunch")
    func datesAndUnread() async throws {
        defer { tidy() }
        let gate   = Gate()
        let client = Client(provider: .codex, promptHandler: { _, _ in
            await gate.enterAndWait()
            return .success("end_turn")
        })
        let model   = await launch(client: client)
        let project = model.sidebar.addProject(from: folder)
        model.sidebar.draftProjectID = project.id
        let id   = model.conversation.conversationID
        let made = Date.now
        func thread(in model: ShellModel) -> SidebarThread? {
            model.sidebar.projects.flatMap(\.threads).first { $0.id == id }
        }

        send("Long job", in: model)
        let filed = try #require(thread(in: model)?.lastMessageAt)
        await gate.waitUntilEntered()
        #expect(await waitUntil { (thread(in: model)?.lastMessageAt ?? made) > filed })
        let sent = try #require(thread(in: model)?.lastMessageAt)

        model.startNewThread()
        await client.emit(.agentMessageChunk(sessionID: "sess-1", text: "The answer"))
        #expect(await waitUntil { (thread(in: model)?.lastMessageAt ?? made) > sent })
        #expect(thread(in: model)?.hasUnreadReply == false)
        await gate.release()
        #expect(await waitUntil { thread(in: model)?.hasUnreadReply == true })
        #expect(thread(in: model)?.status == .finished)
        await model.prepareToQuit()
        #expect(await saved().threads.first?.hasUnreadReply == true)
        #expect(await saved().threads.first?.provider == .codex)

        // The next launch opens the only chat there is, as nothing else was left to go back to.
        var snapshot = await saved()
        snapshot.markInterruptedWork()
        #expect(snapshot.restoreSidebarProjects().projects[0].threads[0].hasUnreadReply)
        let next = await launch()
        #expect(next.sidebar.selectedThreadID == id)
        #expect(thread(in: next)?.hasUnreadReply == false)
        await next.prepareToQuit()
        #expect(await saved().threads.first?.hasUnreadReply == nil)
    }

    @Test("A new chat left with something written is there again, in its project, also after a relaunch")
    func unsentChatIsFoundAgain() async throws {
        defer { tidy() }
        let model   = await launch()
        let mine    = model.sidebar.addProject(name: "Mine", folderURL: folder)
        let other   = model.sidebar.addProject(name: "Other", folderURL: folder.appendingPathComponent("other"))
        let thread  = model.sidebar.createThread(in: other.id, title: "Old", status: .idle).id
        model.openSelectedThread()

        model.startNewThread()
        model.sidebar.draftProjectID = mine.id
        let id = model.conversation.conversationID
        model.conversation.composer.typedDraft = "Not sent yet"

        model.sidebar.selectThread(thread)
        model.openSelectedThread()
        #expect(model.conversation.composer.draft.isEmpty)
        await model.prepareToQuit()

        let next = await launch()
        #expect(next.sidebar.selectedThreadID == thread)
        for model in [model, next] {
            model.startNewThread()
            #expect(model.conversation.conversationID == id)
            #expect(model.conversation.composer.draft == "Not sent yet")
            #expect(model.sidebar.draftProjectID == mine.id)
        }

        // Sent, it is a thread like the others, and the next new chat is another one.
        next.conversation.onFirstMessage?(id, "Not sent yet")
        next.startNewThread()
        #expect(next.conversation.conversationID != id)
        #expect(next.conversation.composer.draft.isEmpty)
    }

    @Test("A history that cannot be read nor backed up is told, and left as it is")
    func blockedHistory() async throws {
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            tidy()
        }
        let bytes = Data("{ half".utf8)
        try bytes.write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        let model = await launch()
        #expect(!model.services.didRecoverConversationsFromFile)
        #expect(model.services.conversationPersistenceError != nil)
        #expect(!model.conversation.prunesAttachments)
        model.conversation.composer.typedDraft = "a"
        await model.prepareToQuit()
        #expect(try Data(contentsOf: file) == bytes)
    }
}
#endif
