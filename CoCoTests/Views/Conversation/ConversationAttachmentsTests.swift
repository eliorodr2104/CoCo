#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import CoCo

/// Follows a pasted image from the composer to the agent, and across a relaunch.
@MainActor
@Suite("Conversation attachments")
final class ConversationAttachmentsTests {

    private actor RecordingClient: ProviderClientProtocol {

        nonisolated let provider = ModelProvider.codex
        nonisolated let updates  = AsyncStream<ProviderSessionUpdate> { $0.finish() }
        private(set) var blocks: [ProviderContentBlock] = []
        let capabilities: ProviderCapabilities
        private var failures: Int

        init(_ capabilities: ProviderCapabilities, failures: Int = 0) {
            self.capabilities = capabilities
            self.failures     = failures
        }

        func connectionState() async -> ProviderConnectionState { .ready(agentName: nil, capabilities: capabilities) }
        func connect() async throws(ProviderError) {}
        func disconnect() async {}
        func newSession(cwd: String, mcpServers: [MCPServerConfig]) async throws(ProviderError) -> String { "s" }
        func cancel(sessionID: String) async throws(ProviderError) {}
        func respondToPermission(requestID: ACPRequestID, optionID: String?) async throws(ProviderError) {}

        func prompt(sessionID: String, blocks: [ProviderContentBlock]) async throws(ProviderError) -> String {
            if failures > 0 {
                failures -= 1
                throw .transportFailed("offline")
            }
            self.blocks = blocks
            return "end_turn"
        }
    }

    private let folder = FileManager.default.temporaryDirectory.appending(path: "coco-attach-\(UUID().uuidString)")
    private var store: AttachmentStore { AttachmentStore(folder: folder.appending(path: "Attachments")) }

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func conversation(
        _ client : RecordingClient = RecordingClient(ProviderCapabilities(imageInput: true)),
        _ source : InMemoryConversationSource = InMemoryConversationSource()
    ) -> ConversationViewModel {
        let conversation = ConversationViewModel(
            conversationID  : UUID(),
            source          : source,
            workspace       : SystemWorkspaceOpening(),
            acpRegistry     : ProviderRegistry(
                profiles     : [.codex: ProviderProfile(provider: .codex, executable: "codex")],
                profileStore : ProviderProfileStore(fileURL: nil),
                mcpStore     : MCPServerStore(fileURL: nil),
                clientFactory: { _, _, _ in client }
            ),
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil),
            attachmentStore : store
        )
        conversation.composer.selectModel(ModelSelection(provider: .codex, model: "m", effort: .low))
        return conversation
    }

    private func wait(for predicate: () async -> Bool) async -> Bool {
        for _ in 0..<400 {
            if await predicate() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    private func image() throws -> Data {
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        return try #require(image.tiffRepresentation)
    }

    private func isPicture(_ preview: AttachmentPreview) -> Bool {
        if case .picture = preview.look { true } else { false }
    }

    private var kept: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: store.folder.path)) ?? []
    }

    @Test("The composer holds the file until its card is there")
    func takesIn() async throws {
        let conversation = conversation()
        conversation.attach([.pasted(try image(), name: "Pasted Image.png")])
        #expect(conversation.composer.isTakingInFiles)
        #expect(await wait { !conversation.composer.isTakingInFiles })
        #expect(conversation.composer.attachments.count == 1)
    }

    @Test("A message does not leave without the file still being read, nor while another chat reads one")
    func waitsForItsFiles() async throws {
        let client = RecordingClient(ProviderCapabilities(imageInput: true))
        let conversation = conversation(client)
        let composer     = conversation.composer
        conversation.workingDirectoryProvider = { [folder] _ in folder }
        let chat = conversation.conversationID
        composer.draft = "What is this?"
        conversation.attach([.pasted(try image(), name: "Pasted Image.png")])
        #expect(!composer.canSend)
        conversation.sendOrQueue()
        composer.isAnswering = true
        conversation.steer()
        conversation.sendOrQueue()
        composer.isAnswering = false
        #expect(composer.draft == "What is this?" && composer.outgoing.isEmpty)

        // The file is not the other chat's.
        conversation.openConversation(UUID())
        #expect(!composer.isTakingInFiles)
        conversation.openConversation(chat)

        #expect(await wait { composer.canSend })
        #expect(composer.attachments.count == 1)
        conversation.sendOrQueue()
        #expect(await wait { await client.blocks.count == 3 })
    }

    @Test("A file read for a chat deleted meanwhile brings nothing of it back")
    func dropsTheFilesOfADeletedChat() async throws {
        let conversation = conversation()
        let chat = conversation.conversationID
        conversation.attach([.pasted(try image(), name: "Pasted Image.png")])
        conversation.openConversation(UUID())
        conversation.discardConversation(chat)

        try await Task.sleep(for: .milliseconds(300))
        #expect(await wait { self.kept.isEmpty })
        #expect(conversation.draft(for: chat) == nil)
        #expect(conversation.composer.attachments.isEmpty)
    }

    @Test("A pasted image has its preview again after a relaunch, and its bytes go when it is removed")
    func survivesARelaunch() async throws {
        let first = conversation()
        first.attach([.pasted(try image(), name: "Pasted Image.png")])
        #expect(await wait { !first.composer.attachments.isEmpty })
        #expect(kept.count == 1)

        let saved  = try JSONEncoder().encode(first.snapshotDrafts())
        let second = conversation()
        second.restoreInitialConversation(
            first.conversationID,
            drafts: try JSONDecoder().decode([UUID: ThreadDraft].self, from: saved)
        )
        let attachment = try #require(second.composer.attachments.first)
        #expect(await wait { self.isPicture(second.composer.previews[attachment]) })
        #expect(kept.count == 1)

        second.composer.removeAttachment(attachment)
        #expect(await wait { self.kept.isEmpty })
    }

    @Test("The agent receives the picture itself, and then CoCo forgets it")
    func delivers() async throws {
        let client = RecordingClient(ProviderCapabilities(imageInput: true))
        let conversation = conversation(client)
        conversation.workingDirectoryProvider = { [folder] _ in folder }
        conversation.attach([.pasted(try image(), name: "Pasted Image.png")])
        #expect(await wait { !conversation.composer.attachments.isEmpty })
        conversation.composer.draft = "What is this?"
        conversation.sendOrQueue()

        // The words, the name of the picture and the picture.
        #expect(await wait { await client.blocks.count == 3 })
        guard case .image(let base64, "image/png") = await client.blocks.last else {
            Issue.record("No picture was sent")
            return
        }
        #expect(AttachmentKind.sniffed(try #require(Data(base64Encoded: base64))) == .png)
        #expect(conversation.composer.attachmentNotice == nil)
        #expect(await wait { self.kept.isEmpty })
    }

    @Test("A message that did not reach the agent keeps its pasted image, to be asked again", arguments: [false, true])
    func keepsWhatFailed(failsAtTheAgent: Bool) async throws {
        let client = RecordingClient(ProviderCapabilities(imageInput: true), failures: failsAtTheAgent ? 1 : 0)
        let source = InMemoryConversationSource()
        let first  = conversation(client, source)
        // Without a folder the message fails before any agent is asked.
        if failsAtTheAgent { first.workingDirectoryProvider = { [folder] _ in folder } }
        first.attach([.pasted(try image(), name: "Pasted Image.png")])
        #expect(await wait { !first.composer.attachments.isEmpty })
        first.sendOrQueue()
        #expect(await wait { !first.composer.isAnswering })
        let message = try #require(await source.exportState().messages[first.conversationID]?.first)
        #expect(await client.blocks.isEmpty)

        // The next launch prunes what nothing mentions, and the message still does.
        let orphan = store.folder.appending(path: "orphan.png")
        try Data([1]).write(to: orphan)
        let second = conversation(client, source)
        second.workingDirectoryProvider = { [folder] _ in folder }
        second.restoreInitialConversation(first.conversationID, drafts: [:])
        #expect(await wait { !self.kept.contains("orphan.png") })
        #expect(kept == [message.attachments.first?.file])

        second.composer.selectModel(ModelSelection(provider: .codex, model: "m", effort: .low))
        second.replay(message.id)
        #expect(await wait { await client.blocks.count == 2 })
        #expect(second.composer.attachmentNotice == nil)
        #expect(await wait { self.kept.isEmpty })
    }

    @Test("Bytes that a waiting message also holds stay until that one is discarded")
    func keepsWhatStillWaits() async throws {
        let conversation = conversation()
        let composer     = conversation.composer
        conversation.attach([.pasted(try image(), name: "Shared.png"), .pasted(try image(), name: "Own.png")])
        #expect(await wait { composer.attachments.count == 2 })
        let shared = composer.attachments[0]
        let own    = composer.attachments[1]
        let queued = QueuedDraft(text: "Again", attachments: [shared], modelSelection: composer.modelSelection)
        composer.enqueue(queued)

        composer.removeAttachment(shared)
        composer.removeAttachment(own)
        #expect(await wait { self.kept == [shared.file] })

        composer.dropOutgoing(id: queued.id)
        #expect(await wait { self.kept.isEmpty })
    }

    @Test("Quotes go ahead of the message and of its files: sent, queued, steered or sent now", arguments: 0 ..< 4)
    func deliversQuotes(way: Int) async throws {
        let client = RecordingClient(ProviderCapabilities(imageInput: true))
        let source = InMemoryConversationSource()
        let conversation = conversation(client, source)
        conversation.workingDirectoryProvider = { [folder] _ in folder }
        let quotes = [
            MessageQuote(messageID: UUID(), authorID: UUID(), text: "one\ntwo", note: "Really?"),
            MessageQuote(messageID: UUID(), authorID: nil, text: "three"),
        ]
        let composer = conversation.composer
        composer.draftQuotes = quotes
        if way == 0 {
            conversation.attach([.pasted(try image(), name: "Pasted Image.png")])
            #expect(await wait { !composer.attachments.isEmpty })
            composer.draft = "And this"
        }
        switch way {
            case 0:
                conversation.sendOrQueue()
            case 1:
                composer.isAnswering = true
                conversation.sendOrQueue()
                let queued = try #require(composer.queue.first)
                composer.isAnswering = false
                conversation.sendNow(queued.id)
            default:
                composer.isAnswering = true
                let steered = try #require(composer.steerCurrentDraft())
                composer.isAnswering = way == 3
                conversation.sendNow(steered.id)
        }

        #expect(await wait { await !client.blocks.isEmpty })
        let message = way == 0 ? "And this" : ""
        #expect(await client.blocks.first == .text(QuoteDelivery.text(of: message, quoting: quotes)))
        #expect(await client.blocks.count == (way == 0 ? 3 : 1))
        let sent = try #require(await source.exportState().messages.values.joined().first)
        #expect(sent.quotes == quotes)
        #expect(sent.text == message)
        #expect(composer.draftQuotes.isEmpty)
    }

    @Test("A file the agent is only pointed to is said to be so")
    func tellsAboutLinks() async throws {
        let archive = folder.appending(path: "backup.zip")
        try Data([0x50, 0x4B, 0x00]).write(to: archive)
        let client = RecordingClient(ProviderCapabilities())
        let conversation = conversation(client)
        conversation.workingDirectoryProvider = { [folder] _ in folder }
        conversation.attach([.file(archive)])
        #expect(await wait { !conversation.composer.attachments.isEmpty })
        conversation.sendOrQueue()

        #expect(await wait { await !client.blocks.isEmpty })
        #expect(conversation.composer.attachmentNotice?.contains("backup.zip") == true)
        #expect(FileManager.default.fileExists(atPath: archive.path))
    }

    @Test("Without a folder the message fails in plain words")
    func explainsAMissingFolder() async throws {
        let source = InMemoryConversationSource()
        let conversation = conversation(RecordingClient(ProviderCapabilities()), source)
        conversation.composer.draft = "Hello"
        conversation.sendOrQueue()

        #expect(await wait { await source.exportState().events.values.joined().contains { $0.type == .executionFailed } })
        let failure = try #require(await source.exportState().events.values.joined().first { $0.type == .executionFailed })
        #expect(failure.detail?.hasPrefix("Choose a project folder") == true)
    }
}
#endif
