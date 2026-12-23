#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
struct PieceTests {

    private func row() async throws -> PreparedRow {
        let source = InMemoryConversationSource()
        let chat   = UUID()
        await source.appendEvent(in: chat, authorID: UUID(), type: .toolStarted, summary: "Ran git push…", timestamp: Date(timeIntervalSince1970: 1))
        await source.appendEvent(
            in: chat, authorID: UUID(), type: .toolFailed, summary: "Error: Ran git push", detail: "Exit code 1\nerror: rejected",
            timestamp: Date(timeIntervalSince1970: 3)
        )
        let window = try await TranscriptWindow.opening(chat, around: nil, from: source)
        let items  = ConversationProjection.project(window, opensToolSteps: true)
        let rows   = await RowPreparation.prepare(
            items, assistantName: "CoCo", width: 700, style: TranscriptStyle(), cache: LayoutMeasurementCache(), pipeline: MarkdownContent()
        ).rows
        return try #require(rows.first { $0.item.disclosure == true })
    }

    @Test("A failed step gives itself whole, and each of its boxes apart, in boxes that stay in the column")
    func pieces() async throws {
        let row     = try await row()
        let failure = try #require(row.failure(ofStep: 0))
        #expect(failure.kind == .failure(title: "git push", exitCode: 1) && failure.note == ToolFailure.request)
        #expect(failure.text == "git push\nExit code 1\nerror: rejected" && failure.excerpt == "git push · exit code 1")

        let boxes = row.text.blocks.indices.filter { row.text.blocks[$0].isCopyable }
        #expect(boxes.compactMap { row.piece(ofBlock: $0)?.kind } == [.command, .output])
        #expect(boxes.compactMap { row.piece(ofBlock: $0)?.text } == ["git push", "Exit code 1\nerror: rejected"])
        for box in boxes {
            let frame = TranscriptRowView.box(at: box, of: row)
            #expect(frame.maxX <= row.geometry.surface.maxX && frame.height > 20)
        }
        // What can be done is at the end of the box that says why, and nowhere on the line.
        #expect(row.text.blocks.last?.kind == .toolActions(index: 0))
        #expect(RowAction.actions(in: row).suffix(2) == [.copyError(step: 0), .askToFix(step: 0)])
    }

    @Test("Nothing is put in a message twice, and a failure needs no words to be sent")
    func takesOnce() async throws {
        let row      = try await row()
        let composer = ComposerViewModel(recipient: "CoCo")
        var told: [Int] = []
        composer.onQuotesChanged = { told.append($0.count) }
        #expect(composer.take(try #require(row.failure(ofStep: 0))) && composer.canSend && composer.draft.isEmpty)
        #expect(!composer.take(try #require(row.failure(ofStep: 0))))
        #expect(composer.take(try #require(row.piece(ofBlock: 1))) && composer.draft == "\u{FFFC}")
        #expect(told == [1, 2])
    }

    @Test("Sent, a piece is text in the place it had, and only what is about the message stays a quote")
    func sends() async throws {
        let row      = try await row()
        let composer = ComposerViewModel(recipient: "CoCo")
        _ = composer.take(try #require(row.failure(ofStep: 0)))
        _ = composer.take(try #require(row.piece(ofBlock: 1)))
        composer.draft = "Why does \u{FFFC} fail?"
        let sent = try #require(composer.takeDraft())
        #expect(sent.text == "Why does `git push` fail?")
        #expect(sent.quotes.map(\.isFailure) == [true])
        #expect(composer.draftQuotes.isEmpty)
    }

    private func piece(_ text: String, _ kind: MessageQuote.Kind) -> MessageQuote {
        MessageQuote(messageID: UUID(), authorID: UUID(), text: text, kind: kind)
    }

    @Test("Every kind of piece is written as Markdown that says no more than it")
    func written() {
        let code = piece("let a = 1\nlet b = 2", .code(language: "swift", file: "a.swift"))
        #expect(PromptPieces.written("Look:\u{FFFC}and fix it", with: [code]) == "Look:\n```swift a.swift\nlet a = 1\nlet b = 2\n```\nand fix it")
        #expect(PromptPieces.written("\u{FFFC}", with: [piece("a `b`", .command)]) == "`` a `b` ``")
        #expect(PromptPieces.written("\u{FFFC}", with: [piece("```\nx\n```", .output)]) == "````\n```\nx\n```\n````")
        #expect(PromptPieces.written("\u{FFFC} \u{FFFC}", with: [piece("so", .excerpt)]) == "“so” ")
        #expect(PromptPieces.written("a\nb", with: []) == "a\nb")
    }

    @Test("In the field a piece is one character, between the words where it was put, and Delete and Undo treat it so")
    func field() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let field  = ComposerScrollView()
        field.frame = NSRect(x: 0, y: 0, width: 400, height: 200)
        window.contentView?.addSubview(field)
        let view   = field.textView
        let one    = field.fittingHeight(forWidth: 400)
        view.replaceText(with: "Why does fail?")
        view.setSelectedRange(NSRange(location: 8, length: 0))
        view.insert(piece("git push", .command), at: nil)
        #expect(view.string == "Why does \u{FFFC} fail?" && view.pieces.map(\.text) == ["git push"])
        view.insertText("always", replacementRange: view.selectedRange())
        #expect(view.string == "Why does \u{FFFC} alwaysfail?")

        view.replaceText(with: "Fix\u{FFFC}", pieces: [piece("a\nb\nc", .output)])
        #expect(view.pieces.count == 1 && field.fittingHeight(forWidth: 400) > 3 * one)
        view.setSelectedRange(NSRange(location: 4, length: 0))
        view.deleteBackward(nil)
        #expect(view.string == "Fix" && view.pieces.isEmpty)
        view.undoManager?.undo()
        #expect(view.pieces.count == 1)

        // A mark from elsewhere is no piece.
        view.replaceText(with: "")
        view.insertText("a\u{FFFC}b", replacementRange: NSRange(location: 0, length: 0))
        view.dropOrphanMarks()
        #expect(view.string == "ab")
    }

    @Test("A piece is saved with what it is, and older quotes are passages")
    func saving() throws {
        let piece = MessageQuote(messageID: UUID(), authorID: UUID(), text: "let a = 1", kind: .code(language: "swift", file: "a.swift"))
        #expect(try JSONDecoder().decode(MessageQuote.self, from: JSONEncoder().encode(piece)) == piece)

        let old = #"{"messageID":"\#(UUID().uuidString)","text":"a"}"#
        #expect(try JSONDecoder().decode(MessageQuote.self, from: Data(old.utf8)).kind == .passage)
    }

    @Test("The agent is told what failed, and what to do about it")
    func delivery() {
        func quote(_ text: String, _ kind: MessageQuote.Kind, _ note: String? = nil) -> MessageQuote {
            MessageQuote(messageID: UUID(), authorID: UUID(), text: text, kind: kind, note: note)
        }
        let failure = quote("git push\nExit code 1", .failure(title: "git push", exitCode: 1), ToolFailure.request)
        let text    = QuoteDelivery.text(of: "Why?", quoting: [failure])
        #expect(text.contains("a step that failed (git push)") && text.contains("> Exit code 1") && text.contains(ToolFailure.request))
        #expect(text.hasSuffix("Why?"))
    }
}
#endif
