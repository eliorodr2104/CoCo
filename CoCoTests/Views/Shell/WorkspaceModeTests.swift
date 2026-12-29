#if os(macOS)
import AppKit
import Testing
@testable import CoCo

/// The chat and the project's files in the app's own window, going from one to the other.
@MainActor
@Suite("Chat and files", .serialized, .timeLimit(.minutes(1)))
struct WorkspaceModeTests {

    private typealias Client = ConversationTurnIsolationTests.ScriptedFakeProviderClient
    private typealias Gate   = ConversationTurnIsolationTests.AsyncGate

    private let project: ProjectFolder
    private let gate   : Gate
    private let client : Client
    private let bench  : ShellBench

    private var model     : ShellModel { bench.model }
    private var chat      : ConversationViewModel { model.conversation }
    private var transcript: TranscriptController { chat.transcript }
    private var field     : ComposerTextView? { chat.field.view?.textView }
    private var file      : URL { project.url("Sources/App.swift") }

    init() throws {
        let gate = Gate()
        self.gate = gate
        client    = Client(provider: .codex) { _, _ in
            await gate.enterAndWait()
            return .success("end_turn")
        }
        project   = try ProjectFolder([
            "Sources/App.swift": (1...300).map { "let value\($0) = \($0)\n" }.joined(),
            "README.md"        : "# Notes\n",
            "picture.png"      : "not really",
        ])
        bench     = ShellBench(engine: BenchTerminalEngine(home: project.base), client: client)
        ShellBench.openChat(in: project.root, of: bench.model)
    }

    /// Sends a message, and has the agent answer it at some length without coming to an end.
    private func beginTurn() async throws {
        chat.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .medium))
        chat.composer.typedDraft = "Long job"
        chat.sendOrQueue()
        await gate.waitUntilEntered()
        let answer = (1...80).map { "Step \($0) of the answer, which is a paragraph of its own." }.joined(separator: "\n\n")
        await client.emit(.agentMessageChunk(sessionID: "sess-1", text: answer))
        try await bench.wait { transcript.contentHeight > 2 * transcript.scrollView.bounds.height }
        await transcript.settle()
        try await bench.rest()
    }

    /// Has the agent come to an end, and the row that says it is at work go.
    private func endTurn() async throws {
        await gate.release()
        try await bench.wait { !chat.composer.isAnswering }
        await transcript.settle()
        try await bench.rest()
    }

    private func scroll(by distance: CGFloat) {
        let clip = transcript.scrollView.contentView
        clip.scroll(to: CGPoint(x: clip.bounds.minX, y: clip.bounds.minY + distance))
        transcript.scrollView.reflectScrolledClipView(clip)
    }

    /// The edge of the window a view is nearer to.
    private func isAtTheEnd(_ view: NSView) -> Bool {
        view.convert(view.bounds, to: nil).midX > bench.window.frame.width - model.toolbar.detailsWidth
    }

    private func press(_ character: String, code: UInt16) throws {
        bench.window.sendEvent(try #require(NSEvent.keyEvent(
            with                       : .keyDown,
            location                   : .zero,
            modifierFlags              : [],
            timestamp                  : 0,
            windowNumber               : bench.window.windowNumber,
            context                    : nil,
            characters                 : character,
            charactersIgnoringModifiers: character,
            isARepeat                  : false,
            keyCode                    : code
        )))
    }

    // MARK: The same chat

    @Test("Going to the files and back leaves the chat as it was: its turn, what is written, selected and in sight")
    func keepsTheChat() async throws {
        try await bench.wait { field?.window === bench.window }
        try await beginTurn()
        let conversation = chat
        let status       = { model.sidebar.projects.flatMap(\.threads).first { $0.id == conversation.conversationID }?.status }
        #expect(chat.composer.isAnswering && status() == .working)

        chat.composer.typedDraft = "Half a thought"
        chat.attach([.file(project.url("README.md"))])
        try await bench.wait { !chat.composer.attachments.isEmpty && field?.string == "Half a thought" }
        let field       = try #require(field)
        let attachments = chat.composer.attachments.map(\.id)
        scroll(by: -700)
        transcript.selectAll()
        model.focusComposer()
        try await bench.wait { field.hasFocus }
        field.setSelectedRange(NSRange(location: 4, length: 2))
        try await bench.rest()
        let offset   = transcript.scrollView.contentView.bounds.minY
        let selected = transcript.bubbleSelection
        let looks    = [transcript.collectionView, field].map(\.effectiveAppearance.name)
        #expect(!selected.isEmpty && !transcript.isAtBottom)

        for _ in 0..<3 {
            for mode in [WorkspaceMode.files, .chat] {
                model.go(to: mode)
                try await bench.rest()
                #expect(isAtTheEnd(field) == (mode == .files) && isAtTheEnd(transcript.scrollView) == (mode == .files))
                #expect(self.field === field && field.window === bench.window && transcript.scrollView.window === bench.window)
                #expect(field.hasFocus && field.selectedRange() == NSRange(location: 4, length: 2))
                #expect(field.string == "Half a thought" && chat.composer.typedDraft == "Half a thought")
                #expect(chat.composer.attachments.map(\.id) == attachments)
                #expect(transcript.bubbleSelection == selected && !transcript.isAtBottom)
                #expect(chat.composer.isAnswering && status() == .working)
                // On the glass of Details its text would be paler than the same code in the editor.
                #expect([transcript.collectionView, field].map(\.effectiveAppearance.name) == looks)
            }
            #expect(abs(transcript.scrollView.contentView.bounds.minY - offset) <= 1)
        }
        #expect(model.conversation === conversation)

        // The answer goes on, and ends as it would have.
        await client.emit(.agentMessageChunk(sessionID: "sess-1", text: "\n\nThe end."))
        await gate.release()
        try await bench.wait { status() == .finished }
        let stats = await client.stats()
        #expect(stats.cancelled.isEmpty && stats.prompts.count == 1 && stats.newSessions == 1)
        #expect(await model.source.exportState().messages[conversation.conversationID]?.last?.text.hasSuffix("The end.") == true)
        await bench.close()
    }

    @Test("However fast it goes back and forth, the chat ends up where it is to be", arguments: [0, 40, 120, 200, 280])
    func hurries(pause: Int) async throws {
        try await bench.wait { field?.window === bench.window }
        let field = try #require(field)
        for turn in 1...4 {
            model.go(to: turn.isMultiple(of: 2) ? .chat : .files)
            try await Task.sleep(for: .milliseconds(pause))
            // Ends in one, and the next time in the other.
            guard turn >= 3 else { continue }

            try await bench.rest()
            for view in [field, transcript.scrollView] {
                #expect(view.window === bench.window && !view.isHiddenOrHasHiddenAncestor, "\(turn)")
                #expect(isAtTheEnd(view) == (turn == 3), "\(turn)")
            }
        }
        await bench.close()
    }

    @Test("Details that were closed over the chat have it again the next time, though they did not hear that it went")
    func comesBack() async throws {
        try await bench.wait { field?.window === bench.window }
        let field = try #require(field)
        model.go(to: .files)
        try await bench.rest()
        model.showsDetails = false
        try await bench.rest()
        model.go(to: .chat)
        try await bench.rest()
        #expect(field.window === bench.window && !isAtTheEnd(field))
        model.go(to: .files)
        try await bench.rest()
        for view in [field, transcript.scrollView] {
            #expect(view.window === bench.window && !view.isHiddenOrHasHiddenAncestor && isAtTheEnd(view))
        }
        await bench.close()
    }

    @Test("The transcript keeps the keyboard and the row it is on, and the editor never takes it by itself")
    func keepsTheKeyboard() async throws {
        try await beginTurn()
        try await endTurn()
        try await bench.wait { transcript.scrollView.window === bench.window }
        model.openInEditor(file)
        try await bench.wait { model.editor.session?.active?.hasKeyboard == true }

        // Out of the file it goes on in the message.
        model.go(to: .chat)
        try await bench.wait { field?.hasFocus == true }

        transcript.takeKeyboard()
        transcript.moveFocus(by: -1)
        let row = transcript.focusedIndex
        #expect(row != nil)
        for mode in [WorkspaceMode.files, .chat, .files] {
            model.go(to: mode)
            try await bench.rest()
            #expect(bench.window.firstResponder === transcript.collectionView)
            #expect(transcript.focusedIndex == row)
        }
        #expect(model.editor.session?.active?.name == "App.swift")
        await bench.close()
    }

    // MARK: Details

    @Test("The files bring Details with the chat in them, which leave with it only when they were opened for it")
    func opensDetails() async throws {
        try await bench.wait { field?.window === bench.window }
        model.go(to: .files)
        #expect(model.showsDetails && model.showsBeside && model.besideTab == .chat)
        try await bench.rest()
        #expect(field.map(isAtTheEnd) == true)

        // Another tab, and the chat's is still there to go back to.
        model.changes.select(.changes)
        model.showsBeside = false
        try await bench.rest()
        #expect(field?.window == nil && model.besideTab == .chat)
        model.focusComposer()
        try await bench.wait { field?.hasFocus == true }
        #expect(model.showsBeside && model.changes.openSections == [.changes])

        // They can be put away for more room, and stay so. Nothing is typed to a chat that is out of sight.
        model.showsDetails = false
        try await bench.rest()
        #expect(model.editor.mode == .files && field?.isHiddenOrHasHiddenAncestor != false && field?.hasFocus != true)
        model.go(to: .chat)
        #expect(field?.hasFocus == true)
        try await bench.rest()
        #expect(!model.showsDetails && field.map(isAtTheEnd) == false)

        model.go(to: .files)
        model.go(to: .chat)
        #expect(!model.showsDetails)

        model.showsDetails = true
        model.go(to: .files)
        model.go(to: .chat)
        #expect(model.showsDetails)
        await bench.close()
    }

    @Test("What needs the chat while another tab hides it brings it back: a new chat, its changes, its terminal")
    func bringsTheChatBack() async throws {
        try await bench.wait { field?.window === bench.window }
        model.go(to: .files)
        model.showsBeside = false
        #expect(!model.isChatShown)
        model.startNewThread()
        #expect(model.isChatShown)

        // The changes are over the composer. The tab they were opened from is there again after them.
        model.showsBeside = false
        model.followDiffCard(isOpen: true)
        #expect(model.isChatShown)
        model.followDiffCard(isOpen: false)
        #expect(!model.isChatShown && model.showsDetails)

        // The terminal on the card is out of sight with the chat, and in the badge.
        model.runTerminalCommand(TerminalCommandSuggestion(label: "Run", command: "sleep 30"))
        try await bench.wait { model.terminals.cardSession(in: model.terminalScope) != nil }
        let id = try #require(model.terminals.cardSession(in: model.terminalScope)?.id)
        try await bench.wait { model.hiddenTerminals.map(\.id) == [id] }
        model.showTerminal(id)
        #expect(model.isChatShown && model.hiddenTerminals.isEmpty)
        await bench.close()
    }

    // MARK: Comments

    @Test("A comment leads to its answer in the chat it was sent from, and there to its lines, wherever those are by now")
    func goesBetweenCommentAndChat() async throws {
        try await bench.wait { field?.window === bench.window }
        chat.composer.selectModel(ModelSelection(provider: .codex, model: "gpt-5.4", effort: .medium))
        model.go(to: .files)
        model.openInEditor(file)
        try await bench.wait { model.editor.session?.active?.surface != nil }
        let document = try #require(model.editor.session?.active)
        document.comment(on: document.storage.mutableString.range(of: "let value120 "))
        let comment = try #require(chat.comments.all.last)
        comment.words = "Why?"
        await chat.comments.send(comment)
        await gate.waitUntilEntered()
        await client.emit(.agentMessageChunk(sessionID: "sess-1", text: "Because."))
        try await bench.wait { comment.reply == "Because." }
        await gate.release()
        try await bench.wait { comment.stage == .answered }

        document.surface?.select(NSRange(location: 0, length: 0))
        document.takeKeyboard()
        try await bench.wait { document.hasKeyboard }
        for _ in 0..<2 { try press("\r", code: 36) }
        try await bench.wait { comment.anchor.lines == 122...122 }

        // Another chat, and that is out of sight.
        let asked = chat.conversationID
        model.startNewThread()
        model.showsBeside = false
        #expect(chat.conversationID != asked && !model.isChatShown)
        chat.comments.onShow(comment)
        #expect(chat.conversationID == asked && model.isChatShown)
        await transcript.settle()
        let answer = try #require(transcript.focusedIndex)
        #expect(transcript.rows[answer].item.messageID == comment.messageID && comment.messageID != nil)

        model.go(to: .chat)
        let quote = try #require(transcript.rows.lazy.compactMap(\.item.quotes.first).first)
        #expect(quote.id == comment.id && quote.anchor?.lines == 120...120)
        transcript.onOpenComment?(quote)
        try await bench.wait { model.editor.preview?.activeLines == 121..<122 }
        await bench.close()
    }

    // MARK: A quick look

    @Test("A file the agent names is shown beside the chat, on its line, and only to be read")
    func looks() async throws {
        try await bench.wait { field?.window === bench.window }
        #expect(transcript.onOpenFile?(file, 120, nil) == true)
        try await bench.wait { model.editor.preview?.activeLines == 119..<120 }
        let preview = try #require(model.editor.preview)
        #expect(model.editor.mode == .chat && model.showsDetails && model.showsBeside && model.besideTab == .file)
        #expect(preview.isPreview && preview.file?.relativePath == "Sources/App.swift")
        #expect(model.editor.session?.tabs.isEmpty == true)
        try await bench.wait { preview.hasKeyboard }
        try press("x", code: 7)
        #expect(preview.storage.length == project.text("Sources/App.swift")?.utf16.count)

        // The same place in the editor, and typing goes there.
        model.editPreview()
        try await bench.wait { model.editor.session?.active?.activeLines == 119..<120 }
        #expect(model.editor.mode == .files && model.editor.preview == nil && model.besideTab == .chat && model.isChatShown)
        try await bench.wait { model.editor.session?.active?.hasKeyboard == true }
        try press("x", code: 7)
        try await bench.wait { project.text("Sources/App.swift")?.contains("\nxlet value120 = 120\n") == true }
        await bench.close()
    }

    @Test("Esc puts the file away and the keyboard back where it was in the chat", arguments: [true, false])
    func leavesTheLook(isWriting: Bool) async throws {
        try await beginTurn()
        try await endTurn()
        chat.composer.typedDraft = "Half a thought"
        if isWriting {
            model.focusComposer()
            try await bench.wait { field?.hasFocus == true && field?.string == "Half a thought" }
            field?.setSelectedRange(NSRange(location: 4, length: 0))
        } else {
            transcript.takeKeyboard()
            transcript.moveFocus(by: -1)
        }
        scroll(by: -500)
        try await bench.rest()
        let row    = transcript.focusedIndex
        let offset = transcript.scrollView.contentView.bounds.minY

        #expect(transcript.onOpenFile?(file, 12, nil) == true)
        try await bench.wait { model.editor.preview?.hasKeyboard == true }
        try await bench.rest()
        try press("\u{1b}", code: CodeEditorHost.escape)
        try await bench.wait { model.editor.preview == nil }
        #expect(isWriting ? field?.hasFocus == true : bench.window.firstResponder === transcript.collectionView)
        #expect(transcript.focusedIndex == row && field?.string == "Half a thought")
        if isWriting { #expect(field?.selectedRange() == NSRange(location: 4, length: 0)) }
        // They were there only for the file.
        #expect(!model.showsDetails)
        try await bench.rest()
        #expect(abs(transcript.scrollView.contentView.bounds.minY - offset) <= 1)
        await bench.close()
    }

    @Test("A file that can not be shown says so beside the chat, and Esc leaves that too")
    func leavesANote() async throws {
        // A new chat has the next words by itself.
        try await bench.wait { field?.hasFocus == true }
        transcript.takeKeyboard()
        try "secret".write(to: project.outside.appending(path: "key.txt"), atomically: true, encoding: .utf8)
        #expect(transcript.onOpenFile?(project.outside.appending(path: "key.txt"), nil, nil) == true)
        try await bench.wait { model.editor.preview?.phase == .failed(.outsideProject) }
        #expect(model.editor.preview?.storage.length == 0)
        try await bench.rest()
        try press("\u{1b}", code: CodeEditorHost.escape)
        try await bench.wait { model.editor.preview == nil }
        #expect(bench.window.firstResponder === transcript.collectionView)
        await bench.close()
    }

    @Test("Code is shown where its name is also a film's", arguments: ["app.ts", "vite.config.mts", "logo.svg"])
    func looksAtCode(name: String) async throws {
        try project.write("export const answer = 42\n", to: name)
        #expect(transcript.onOpenFile?(project.url(name), nil, nil) == true)
        try await bench.wait { model.editor.preview?.phase == .open }
        await bench.close()
    }

    @Test("A picture, and any file without a project, is left to its own app; in the files a link opens a tab")
    func leavesOthers() async throws {
        try await bench.wait { field?.window === bench.window }
        #expect(transcript.onOpenFile?(project.url("picture.png"), nil, nil) == false)
        model.go(to: .files)
        #expect(transcript.onOpenFile?(file, 5, nil) == true)
        try await bench.wait { model.editor.session?.active?.activeLines == 4..<5 }
        #expect(model.editor.preview == nil)

        model.sidebar.draftProjectID = nil
        try await bench.wait { model.editor.session == nil }
        #expect(transcript.onOpenFile?(file, nil, nil) == false)
        await bench.close()
    }
}
#endif
