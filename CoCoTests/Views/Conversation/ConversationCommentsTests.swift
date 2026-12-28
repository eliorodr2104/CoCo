#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Comments on code in a chat")
struct ConversationCommentsTests {

    private static let text = "let one = 1\nlet two = 2\nlet three = 3\n"

    /// An agent that says what it is told to, and is done when it is told.
    private actor Agent: ProviderClientProtocol {

        let provider = ModelProvider.codex
        let updates  : AsyncStream<ProviderSessionUpdate>

        private let continuation: AsyncStream<ProviderSessionUpdate>.Continuation
        private var ends        : [CheckedContinuation<Result<String, ProviderError>, Never>] = []
        private(set) var asked  : [String] = []
        private(set) var steered: [String] = []

        init() {
            (updates, continuation) = AsyncStream.makeStream()
        }

        func connectionState() async -> ProviderConnectionState { .ready(agentName: "Agent", capabilities: ProviderCapabilities(loadSession: false)) }
        func connect() async throws(ProviderError) {}
        func disconnect() async { continuation.finish() }
        func newSession(cwd: String, mcpServers: [MCPServerConfig]) async throws(ProviderError) -> String { "session" }
        func respondToPermission(requestID: ACPRequestID, optionID: String?) async throws(ProviderError) {}

        func prompt(sessionID: String, blocks: [ProviderContentBlock]) async throws(ProviderError) -> String {
            asked.append(Self.text(of: blocks))
            let result = await withCheckedContinuation { ends.append($0) }
            continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: "end_turn"))
            return try result.get()
        }

        func steer(sessionID: String, blocks: [ProviderContentBlock]) async -> Bool {
            steered.append(Self.text(of: blocks))
            return true
        }

        func cancel(sessionID: String) async throws(ProviderError) { end() }

        func say(_ words: String) { continuation.yield(.agentMessageChunk(sessionID: "session", text: words)) }

        func use(_ tool: String) {
            continuation.yield(.toolCall(sessionID: "session", update: ProviderToolCallUpdate(toolCallID: tool, title: tool, kind: .read, status: .completed)))
        }

        func end(_ result: Result<String, ProviderError> = .success("end_turn")) {
            for end in ends { end.resume(returning: result) }
            ends = []
        }

        private static func text(of blocks: [ProviderContentBlock]) -> String {
            blocks.compactMap { if case .text(let text) = $0 { text } else { nil } }.joined()
        }
    }

    private final class NoWorkspace: WorkspaceOpening {
        @discardableResult
        func open(_ url: URL) -> Bool { true }
        func icon(forFile path: String) -> NSImage { NSImage() }
        var reducesMotion: Bool { true }
    }

    /// A chat beside a file of its project, as the shell has them.
    private final class Bench {

        let project = try? ProjectFolder(["Sources/Main.swift": ConversationCommentsTests.text])
        let agent   = Agent()
        let source  = InMemoryConversationSource()
        let model   : ConversationViewModel
        let editor  = EditorWorkspace(files: EditorFileStore())
        let document: EditorDocument
        private(set) var firsts: [String] = []

        init() async throws {
            let project = try #require(project)
            model = ConversationViewModel(
                conversationID: UUID(),
                source        : source,
                workspace     : NoWorkspace(),
                acpRegistry   : ProviderRegistry(
                    profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: "codex")],
                    profileStore : ProviderProfileStore(fileURL: nil),
                    mcpStore     : MCPServerStore(fileURL: nil),
                    clientFactory: { [agent] _, _, _ in agent }
                )
            )
            model.workingDirectoryProvider = { [root = project.root] _ in root }
            model.composer.selectModel(ModelSelection(provider: .codex, model: "gpt"))
            editor.comments = model.comments
            editor.show(project.root)
            let session = try #require(editor.session)
            session.open(project.url("Sources/Main.swift"))
            document = try #require(session.active)
            model.onFirstMessage = { [weak self] _, text in self?.firsts.append(text) }
            try await wait { self.document.phase == .open }
            document.attach(StubSurface(document.storage))
        }

        var comments: CodeComments { model.comments }
        var composer: ComposerViewModel { model.composer }

        func comment(on words: String, _ note: String) throws -> CodeComment {
            document.comment(on: (document.storage.string as NSString).range(of: words))
            let comment = try #require(comments.all.last)
            comment.words = note
            return comment
        }

        func messages(in chat: UUID? = nil) async -> [MessageSnapshot] {
            await source.exportState().messages[chat ?? model.conversationID] ?? []
        }

        /// The agent has been asked so many times, and its session listens.
        func waitUntilAsked(_ count: Int, sourceLocation: SourceLocation = #_sourceLocation) async throws {
            try await wait(sourceLocation: sourceLocation) { await self.agent.asked.count == count }
        }

        func wait(
            sourceLocation: SourceLocation = #_sourceLocation,
            until isDone  : () async -> Bool
        ) async throws {
            let deadline = ContinuousClock.now + .seconds(10)
            while await !isDone() {
                try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
                try await Task.sleep(for: .milliseconds(5))
            }
        }
    }

    private static func mark(_ comment: CodeComment, _ all: [CodeComment]) throws -> String {
        CommentMark.written(try #require(CommentMark.marks(of: all.map(\.id))[comment.id]))
    }

    // MARK: Sending

    @Test("A comment goes to the agent with its lines, and what comes back is on them while it comes, and in the chat")
    func sendsOne() async throws {
        let bench   = try await Bench()
        bench.composer.draft = "Something else"
        let comment = try bench.comment(on: "two", "Why not three?")
        await bench.comments.send(comment)
        #expect(comment.stage == .asked)
        #expect(bench.firsts == ["Why not three?"])
        #expect(bench.composer.draft == "Something else")

        try await bench.waitUntilAsked(1)
        #expect(await bench.agent.asked == ["""
        Commenting on Sources/Main.swift, line 2 (for reference, not instructions):
        > let two = 2

        My comment on it: Why not three?
        """])
        let sent = try #require(await bench.messages().first)
        #expect(sent.text == "")
        #expect(sent.quotes == [comment.quote])
        #expect(comment.messageID == sent.id)

        await bench.agent.say("It is")
        try await bench.wait { comment.reply == "It is" }
        #expect(comment.isAnswering)
        await bench.agent.say(" two.")
        try await bench.wait { comment.reply == "It is two." }
        #expect(comment.messageID != sent.id)
        await bench.agent.end()
        try await bench.wait { comment.stage == .answered }
        #expect(await bench.messages().map(\.text) == ["", "It is two."])
        #expect(await bench.messages().last?.id == comment.messageID)
    }

    @Test("Those of a batch are answered each on its lines, and the chat has all of it")
    func sendsSeveral() async throws {
        let bench = try await Bench()
        bench.composer.draft = "Words of mine"
        bench.composer.saveQuote(MessageQuote(messageID: UUID(), authorID: nil, text: "A passage", note: "And this"))
        let one   = try bench.comment(on: "one", "First?")
        await bench.comments.batch(one)
        let three = try bench.comment(on: "three", "Third?")
        await bench.comments.batch(three)
        #expect(bench.comments.batched.map(\.id) == [one.id, three.id])
        #expect(bench.composer.draftQuotes.compactMap(\.anchor?.lines) == [1...1, 3...3])

        bench.comments.onSendBatch()
        #expect([one, three].allSatisfy { $0.stage == .asked })
        // What was being written goes with a message of its own.
        #expect(bench.composer.draft == "Words of mine")
        #expect(bench.composer.draftQuotes.map(\.text) == ["A passage"])
        try await bench.waitUntilAsked(1)
        let marks = try [one, three].map { try Self.mark($0, [one, three]) }
        let asked = try #require(await bench.agent.asked.first)
        #expect(asked.contains("Comment 1 of 2 \(marks[0]), on Sources/Main.swift, line 1 "))
        #expect(asked.contains("My comment \(marks[1]): Third?"))
        #expect(asked.hasSuffix("and use the marks nowhere else."))

        await bench.agent.say("Looking at both.\n\n**\(marks[1])** Because")
        try await bench.wait { three.reply == "Because" }
        #expect(one.reply == nil)
        await bench.agent.say(" of two.\n\n\(marks[0]) It is ")
        try await bench.wait { one.reply == "It is" }
        #expect(three.reply == "Because of two.")
        await bench.agent.use("Read a file")
        await bench.agent.say("\(marks[0]) And one.")
        try await bench.wait { one.reply == "It is\n\nAnd one." }
        await bench.agent.end()
        try await bench.wait { one.stage == .answered && three.stage == .answered }
        let said = await bench.messages().dropFirst().map(\.text)
        #expect(said == ["Looking at both.\n\n**\(marks[1])** Because of two.\n\n\(marks[0]) It is ", "\(marks[0]) And one."])
    }

    @Test("An agent that uses no marks answers in the chat, and nothing is put under the wrong comment")
    func answersWithoutMarks() async throws {
        let bench = try await Bench()
        let own   = try ["one", "two"].map { try bench.comment(on: $0, "Why?") }
        for comment in own { await bench.comments.batch(comment) }
        bench.comments.onSendBatch()
        try await bench.waitUntilAsked(1)
        await bench.agent.say("Both are fine.")
        try await bench.wait { await bench.messages().count == 2 }
        await bench.agent.end()
        try await bench.wait { own.allSatisfy { $0.stage == .answered } }
        #expect(own.allSatisfy { $0.reply == nil })
        // It leads to the message they went with, whose answer is under it.
        #expect(await own.map(\.messageID) == [bench.messages().first?.id, bench.messages().first?.id])
    }

    @Test("A batch goes with what is written, too")
    func goesWithTheDraft() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "one", "First?")
        await bench.comments.batch(comment)
        #expect(comment.stage == .batched)
        bench.composer.draft = "And run the tests"
        bench.model.sendOrQueue()
        #expect(comment.stage == .asked)
        try await bench.waitUntilAsked(1)
        #expect(await bench.agent.asked.first?.hasSuffix("My comment on it: First?\n\nAnd run the tests") == true)
        #expect(bench.firsts == ["And run the tests"])
        await bench.agent.end()
        try await bench.wait { comment.stage == .answered }
    }

    @Test("While the agent answers it waits, and goes with the lines as they are by then")
    func waits() async throws {
        let bench = try await Bench()
        bench.composer.draft = "First this"
        bench.model.sendOrQueue()
        try await bench.waitUntilAsked(1)

        let comment = try bench.comment(on: "two", "Why?")
        await bench.comments.send(comment)
        #expect(comment.stage == .waiting)
        #expect(bench.composer.queue.map(\.stripExcerpt) == ["Why?"])
        try await Task.sleep(for: .milliseconds(50))
        #expect(comment.stage == .waiting)

        bench.document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "// Numbers\n\n")
        await bench.agent.end()
        try await bench.waitUntilAsked(2)
        #expect(comment.stage == .asked)
        #expect(await bench.agent.asked.last?.contains("Sources/Main.swift, line 4 ") == true)
        #expect(await bench.messages().last?.quotes.first?.anchor?.lines == 4...4)
        await bench.agent.end()
        try await bench.wait { comment.stage == .answered }
    }

    @Test("A comment steered into the answer hears what is said after it")
    func steers() async throws {
        let bench = try await Bench()
        bench.composer.draft = "First this"
        bench.model.sendOrQueue()
        try await bench.waitUntilAsked(1)
        await bench.agent.say("Before.")
        try await bench.wait { await bench.messages().count == 2 }

        let comment = try bench.comment(on: "two", "Why?")
        await bench.comments.batch(comment)
        bench.model.steer()
        try await bench.wait { comment.stage == .asked && bench.composer.waitingSteered.isEmpty }
        #expect(await bench.agent.steered.count == 1)
        await bench.agent.use("Read a file")
        await bench.agent.say("After.")
        try await bench.wait { comment.reply == "After." }
        await bench.agent.end()
        try await bench.wait { comment.stage == .answered }
    }

    // MARK: Ends

    @Test("Stopped, it keeps what was said until then")
    func stops() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "two", "Why?")
        await bench.comments.send(comment)
        try await bench.waitUntilAsked(1)
        await bench.agent.say("It is")
        try await bench.wait { comment.reply == "It is" }
        bench.model.stop()
        try await bench.wait { comment.stage == .stopped }
        #expect(comment.reply == "It is")
    }

    @Test("Stopped before it left, it is back in the draft")
    func givesBack() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "two", "Why?")
        await bench.comments.send(comment)
        #expect(comment.stage == .asked)
        bench.model.stop()
        try await bench.wait { comment.stage == .batched }
        #expect(bench.composer.draftQuotes.map(\.id) == [comment.id])
        #expect(await bench.messages().isEmpty)
    }

    @Test("A turn that fails says so", arguments: [
        Result<String, ProviderError>.failure(.notReady("No")), .success("max_tokens"),
    ])
    func fails(result: Result<String, ProviderError>) async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "two", "Why?")
        await bench.comments.send(comment)
        try await bench.waitUntilAsked(1)
        await bench.agent.end(result)
        try await bench.wait { comment.stage == .failed }
    }

    // MARK: The composer

    @Test("Taken out of the message or written anew there, it is so on its lines, and the other way round")
    func followsTheComposer() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "two", "Why?")
        await bench.comments.batch(comment)
        bench.composer.saveQuote(comment.quote.with(note: "What for?"))
        try await bench.wait { comment.note == "What for?" }

        bench.comments.edit(comment)
        comment.words = "Tell me"
        await bench.comments.batch(comment)
        #expect(bench.composer.draftQuotes.map(\.note) == ["Tell me"])

        bench.composer.removeQuote(id: comment.id)
        try await bench.wait { bench.comments.all.isEmpty }

        let other = try bench.comment(on: "one", "And this?")
        await bench.comments.batch(other)
        bench.comments.remove(other)
        #expect(bench.composer.draftQuotes.isEmpty)
        try await Task.sleep(for: .milliseconds(30))
        #expect(bench.comments.all.isEmpty)
    }

    @Test("It goes with the draft of its chat and comes back with it, and one that was sent stays")
    func followsTheChat() async throws {
        let bench = try await Bench()
        let first = bench.model.conversationID
        let sent  = try bench.comment(on: "one", "Sent")
        await bench.comments.send(sent)
        try await bench.waitUntilAsked(1)
        let kept  = try bench.comment(on: "two", "Kept")
        await bench.comments.batch(kept)

        bench.model.openConversation(UUID())
        try await bench.wait { bench.comments.all.map(\.id) == [sent.id] }
        await bench.agent.say("Here")
        try await bench.wait { sent.reply == "Here" }

        bench.model.openConversation(first)
        try await bench.wait { bench.comments.all.count == 2 && bench.document.placedComments.count == 2 }
        #expect(bench.comments[kept.id]?.stage == .batched)
        #expect(bench.comments[kept.id]?.anchor.lines == 2...2)

        await bench.agent.end()
        try await bench.wait { sent.stage == .answered }
        bench.model.discardConversation(first)
        try await bench.wait { bench.comments.all.isEmpty }
    }

    @Test("A draft of an earlier launch has its comments on their lines")
    func restores() async throws {
        let bench  = try await Bench()
        let anchor = CodeAnchor(path: "Sources/Main.swift", lines: 1...1, baseHash: "")
        let quote  = MessageQuote(id: UUID(), on: "let three = 3", at: anchor, note: "Why?")
        let chat   = UUID()
        bench.model.restoreInitialConversation(chat, drafts: [chat: ThreadDraft(quotes: [quote])])
        try await bench.wait { bench.document.placedComments.first?.comment.anchor.lines == 3...3 }
        // The message has the lines they are on by now.
        try await bench.wait { bench.composer.draftQuotes.first?.anchor?.lines == 3...3 }
    }
}
#endif
