#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI
import Testing
@testable import CoCo

/// What is said of the lines in the text itself: the three ways to begin, the field, and the answer under them.
@MainActor
@Suite("Comment cards", .serialized, .timeLimit(.minutes(1)))
final class CommentCardsTests: EditorBench {

    private typealias Card = NSHostingView<EditorCommentCard>

    /// As tall as a line is with the font the tests have.
    private static let line: CGFloat = 18

    /// Has the key a comment is put with the next message with, and counts how often it is pressed.
    private final class Button: NSMenuItem {

        private(set) var count = 0

        init() {
            super.init(title: "Send", action: #selector(press), keyEquivalent: "\r")
            target = self
        }

        required init(coder: NSCoder) { super.init(coder: coder) }

        @objc private func press() { count += 1 }
    }

    private let comments = CodeComments()
    private var sent     : [[MessageQuote]] = []
    private var batched  : [MessageQuote] = []

    /// A file on screen that can be commented on.
    private func open(
        _ text   : String = EditorBench.lines,
        in folder: ProjectFolder,
        isPreview: Bool = false
    ) async throws -> (document: EditorDocument, surface: CodeEditorSurface) {
        comments.onSend  = { [weak self] in self?.sent.append($0) }
        comments.onBatch = { [weak self] in self?.batched.append($0) }
        let (document, surface) = try await editor(of: text, in: folder, isPreview: isPreview, comments: comments)
        place(surface)
        surface.takeKeyboard()
        return (document, surface)
    }

    private func cards(in surface: CodeEditorSurface) -> [Card] { views(Card.self, in: surface) }

    private func field(in surface: CodeEditorSurface) -> ComposerTextView? { views(ComposerTextView.self, in: surface).first }

    /// Waits until the only card has as much room as it takes, and returns where that is.
    private func settled(in surface: CodeEditorSurface, _ isDone: (CGRect) -> Bool = { _ in true }) async throws -> CGRect {
        var last = CGRect.null
        try await wait {
            window.layoutIfNeeded()
            defer { last = cards(in: surface).first.map { place(of: $0, in: surface) } ?? .null }
            return cards(in: surface).first.map { place(of: $0, in: surface) } == last && isDone(last)
        }
        return last
    }

    private func range(of words: String, in document: EditorDocument) -> NSRange { document.storage.mutableString.range(of: words) }

    /// One that was said, and can be seen.
    private func comment(_ stage: CodeComment.Stage, reply: String? = nil) throws -> CodeComment {
        let quote   = MessageQuote(id: UUID(), on: "a", at: CodeAnchor(path: "a.swift", lines: 1...1, baseHash: ""), note: "Why?")
        let comment = try #require(CodeComment(quote, in: URL(filePath: "/tmp")))
        comment.stage     = stage
        comment.provider  = comment.isHeld ? nil : .codex
        comment.reply     = reply
        comment.isInSight = true
        return comment
    }

    /// Its card alone in the window, with the text beginning at 40.
    private func show(_ comment: CodeComment, reducesMotion: Bool = false) -> NSView {
        let card = NSHostingView(
            rootView: EditorCommentCard(
                comment : comment,
                comments: comments,
                style   : EditorStyle(theme: .graphite, appearance: .light, typography: .default),
                width   : 420,
                inset   : 40,
                onLeave : { _ in },
                onHeight: { _ in }
            )
            .environment(\._accessibilityReduceMotion, reducesMotion)
        )
        window.contentView = card
        window.layoutIfNeeded()
        return card
    }

    /// What there is to press on a card, as VoiceOver has it.
    private func buttons(on comment: CodeComment) -> [AnyObject] {
        // SwiftUI tells of it only while somebody listens. Nothing else runs until nobody does again.
        func listen(_ isOn: Bool) {
            let set = NSSelectorFromString("accessibilitySetValue:forAttribute:")
            NSApplication.shared.perform(set, with: NSNumber(value: isOn), with: "AXEnhancedUserInterface")
        }
        func buttons(in element: AnyObject) -> [AnyObject] {
            (element.accessibilityRole?() == .button ? [element] : [])
                + (element.accessibilityChildren?() ?? []).flatMap { buttons(in: $0 as AnyObject) }
        }
        listen(true)
        defer { listen(false) }
        return buttons(in: show(comment))
    }

    // MARK: Writing

    @Test("The field is under the last of the lines, has room of its own there and the keyboard, and the lines are where they were")
    func opens() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        surface.select(range(of: "ne 3\nline 4\nli", in: document))
        document.comment()
        let card = try await settled(in: surface)
        #expect(card.minX == 0 && card.width == surface.view.bounds.width)
        #expect(card.minY == 5 * Self.line && card.height > 60)
        #expect(try top(of: 6, in: surface) == card.maxY)
        #expect(document.storage.string == Self.lines)

        let field = try #require(field(in: surface))
        try await wait { window.firstResponder === field }
        #expect(field.placeholder == "Comment on lines 3-5…")
        #expect(surface.hasKeyboard)
    }

    @Test("↩ sends it and gives the keyboard back, with nothing selected that the next key would take the place of")
    func sends() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        surface.select(document.storage.mutableString.lineRange(for: range(of: "line 3\nline 4", in: document)))
        document.comment()
        _ = try await settled(in: surface)
        let field = try #require(field(in: surface))
        field.insertText("Why not one?", replacementRange: field.selectedRange())
        field.insertNewline(nil)
        #expect(window.firstResponder === surface.canvas)
        try await wait { !sent.isEmpty }
        #expect(sent.map { $0.map(\.note) } == [["Why not one?"]])
        #expect(sent.first?.first?.text == "line 3\nline 4")
        #expect(sent.first?.first?.anchor?.lines == 3...4)

        #expect(surface.selection == NSRange(location: range(of: "line 3", in: document).location, length: 0))
        surface.canvas.insertText("x")
        #expect(document.storage.string == Self.lines.replacing("line 3\n", with: "xline 3\n"))
    }

    @Test("⌘↩ in the field puts it with the next message, and nobody else has the key")
    func batches() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        // In the place of the chat's button with this key: what the editor leaves gets to the menus.
        let button = Button()
        let menu   = try #require(NSApplication.shared.mainMenu?.items.first?.submenu)
        menu.addItem(button)
        defer { menu.removeItem(button) }
        try press("\r")
        #expect(button.count == 1)

        document.comment()
        _ = try await settled(in: surface)
        let field = try #require(field(in: surface))
        try await wait { window.firstResponder === field }
        // Nothing is said yet.
        try press("\r")
        #expect(window.firstResponder === field)

        field.insertText("Why?", replacementRange: field.selectedRange())
        try press("\r")
        #expect(window.firstResponder === surface.canvas)
        try await wait { !batched.isEmpty }
        #expect(batched.map(\.note) == ["Why?"] && sent.isEmpty)
        #expect(comments.batched.count == 1)
        #expect(document.storage.string == Self.lines)
        #expect(button.count == 1)
    }

    @Test("Esc leaves nothing: no card, no room, and what was selected still is")
    func cancels() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        let words = range(of: "line 3\nline 4", in: document)
        surface.select(words)
        document.comment()
        _ = try await settled(in: surface)
        let field = try #require(field(in: surface))
        field.insertText("Never mind", replacementRange: field.selectedRange())
        field.onEscape?()
        window.layoutIfNeeded()
        #expect(cards(in: surface).isEmpty && comments.all.isEmpty)
        #expect(try top(of: 6, in: surface) == 5 * Self.line)
        #expect(window.firstResponder === surface.canvas && surface.selection == words)
    }

    @Test("A click elsewhere closes a field with nothing new in it once the button is up, and none with words that are not said yet")
    func clicksElsewhere() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        func mouse(_ type: NSEvent.EventType, at point: CGPoint) async throws {
            NSApplication.shared.sendEvent(try self.mouse(type, at: point, in: surface))
            // Whatever comes of it has by then.
            _ = try await settled(in: surface)
        }
        document.comment()
        let card      = try await settled(in: surface)
        let elsewhere = CGPoint(x: 80, y: card.maxY + 5)
        let comment   = try #require(comments.all.first)
        let field     = try #require(field(in: surface))
        try await wait { window.firstResponder === field }
        // On the card itself, or while the button is held.
        try await mouse(.leftMouseUp, at: CGPoint(x: card.midX, y: card.midY))
        try await mouse(.leftMouseDown, at: elsewhere)
        #expect(comments.all.map(\.id) == [comment.id])

        // A word that is being composed is not told to anybody yet.
        field.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(comment.isBlank)
        try await mouse(.leftMouseUp, at: elsewhere)
        #expect(comments.all.map(\.id) == [comment.id] && field.string == "か")
        field.insertText("Why?", replacementRange: field.markedRange())
        try await mouse(.leftMouseUp, at: elsewhere)
        #expect(comment.isWriting && comment.words == "Why?")

        // Opened again, it is as it was saved.
        await comments.batch(comment)
        comments.edit(comment)
        _ = try await settled(in: surface) { $0.height == card.height }
        try await mouse(.leftMouseUp, at: elsewhere)
        #expect(!comment.isWriting && comment.stage == .batched && comment.note == "Why?")

        document.comment(on: range(of: "line 1", in: document))
        // The first of two clicks may be what opened it.
        NSApplication.shared.sendEvent(try self.mouse(.leftMouseUp, at: CGPoint(x: 80, y: 250), times: 2, in: surface))
        _ = try await settled(in: surface)
        #expect(comments.all.count == 2)
        NSApplication.shared.sendEvent(try self.mouse(.leftMouseUp, at: CGPoint(x: 80, y: 250), in: surface))
        try await wait { comments.all.map(\.id) == [comment.id] }
        #expect(document.storage.string == Self.lines)
    }

    @Test("It grows with what is written in it, and the text makes room for that")
    func grows() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        document.comment()
        let first = try await settled(in: surface)
        let field = try #require(field(in: surface))
        field.insertText("One\nTwo\nThree", replacementRange: field.selectedRange())
        let more = try await settled(in: surface) { $0.height > first.height + 20 }
        #expect(more.minY == first.minY)
        #expect(try top(of: 2, in: surface) == more.maxY)

        field.selectAll(nil)
        field.insertText("One", replacementRange: field.selectedRange())
        let less = try await settled(in: surface) { $0.height == first.height }
        #expect(try top(of: 2, in: surface) == less.maxY)
    }

    // MARK: The answer

    @Test("The answer comes in under what was said, line by line, and scrolls once it is long")
    func answers() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        document.comment()
        let comment = try #require(comments.all.first)
        comment.words = "Why?"
        await comments.send(comment)
        let asked = try await settled(in: surface)

        let turn    = ConversationTurn(conversationID: UUID(), provider: .claudeCode)
        let message = UUID()
        comments.begin([comment.quote], in: turn, of: folder.root)
        #expect(EditorCommentCard.words(for: comment) == "Claude is on it")
        comments.hear("Because **one** is not enough.", in: message, of: turn.id, goesOn: true)
        #expect(EditorCommentCard.words(for: comment) == "Claude is answering")
        let short = try await settled(in: surface) { $0.height > asked.height + 15 }
        let row   = try #require(views(TranscriptRowView.self, in: surface).first)
        #expect(row.row?.text.string == "Because one is not enough.")
        // The last of its words is in the card.
        #expect(place(of: row, in: surface).minY + (row.row?.geometry.surface.maxY ?? 0) <= short.maxY)
        #expect(try top(of: 2, in: surface) == short.maxY)

        comments.hear((1...80).map { "Line \($0) of the answer.\n\n" }.joined(), in: message, of: turn.id, goesOn: false)
        comments.end(turn.id, as: .answered)
        let long = try await settled(in: surface) { $0.height > asked.height + CommentReplyView.maxHeight }
        #expect(long.height < asked.height + CommentReplyView.maxHeight + 30)
        // What scrolls there leaves the buttons over it alone: under them the card has had 8 more, and 10 under itself.
        let scroll = try #require(views(TranscriptRowView.self, in: surface).first?.enclosingScrollView)
        #expect(place(of: scroll, in: surface).minY >= asked.maxY - 18)
        #expect(place(of: scroll, in: surface).maxY <= long.maxY - 10)
        #expect(EditorCommentCard.words(for: comment) == "Claude answered")

        // Put away, it leaves its lines as they were. The chat goes on having it.
        comments.remove(comment)
        window.layoutIfNeeded()
        #expect(cards(in: surface).isEmpty)
        #expect(try top(of: 2, in: surface) == Self.line)
    }

    @Test("Each stage says what is to come of it", arguments: [
        (CodeComment.Stage.batched, false, "In your next message"),
        (.waiting, false, "Goes once the agent is done"),
        (.asked, false, "Codex is on it"),
        (.asked, true, "Codex is answering"),
        (.answered, false, "Codex answered in the chat"),
        (.answered, true, "Codex answered"),
        (.stopped, true, "Codex was stopped"),
        (.failed, false, "Codex could not answer"),
    ])
    func words(stage: CodeComment.Stage, isAnswered: Bool, words: String) throws {
        let quote   = MessageQuote(id: UUID(), on: "a", at: CodeAnchor(path: "a.swift", lines: 1...1, baseHash: ""), note: "b")
        let comment = try #require(CodeComment(quote, in: URL(filePath: "/tmp")))
        comment.provider = .codex
        comment.stage    = stage
        comment.reply    = isAnswered ? "c" : nil
        #expect(EditorCommentCard.words(for: comment) == words)
        #expect(!words.contains("—"))
    }

    @Test("The person’s words are on a ground of their own, in the field and after, and the answer is under them on the card itself")
    func grounds() throws {
        let new = CodeComment(
            on   : "a",
            at   : CodeAnchor(path: "a.swift", lines: 1...1, baseHash: ""),
            in   : URL(filePath: "/tmp"),
            range: NSRange(location: 0, length: 1)
        )
        for comment in [new, try comment(.batched), try comment(.answered, reply: "Because.")] {
            let card  = show(comment, reducesMotion: true)
            let image = try #require(card.bitmapImageRepForCachingDisplay(in: card.bounds))
            card.cacheDisplay(in: card.bounds, to: image)
            func color(_ x: CGFloat, _ y: CGFloat) -> NSColor? {
                let scale = CGFloat(image.pixelsWide) / card.bounds.width
                return image.colorAt(x: Int(x * scale), y: Int(y * scale))
            }
            // Before the words, and at the edge of the card. The card begins 6 under the line, and what is in it 8 under that.
            let (own, plain) = (color(46, 32), color(36, 32))
            #expect(own != nil && own != plain)
            #expect(color(46, 58) == plain)
        }
    }

    @Test("Each stage has its own few things to do, and none that only puts the card away", arguments: [
        (CodeComment.Stage.batched, ["Edit comment", "Delete comment", "Send Now"]),
        (.waiting, []),
        (.asked, ["Show in Chat", "Delete comment from the editor"]),
        (.answered, ["Show in Chat", "Delete comment from the editor"]),
        (.stopped, ["Show in Chat", "Delete comment from the editor"]),
        (.failed, ["Show in Chat", "Delete comment from the editor"]),
    ])
    func buttons(stage: CodeComment.Stage, labels: [String]) throws {
        let comment = try comment(stage)
        comments.add(comment)
        #expect(buttons(on: comment).map { $0.accessibilityLabel?() } == labels)
    }

    @Test("While it is written it can be sent once there is something in it, and saved where it is in a message already")
    func buttonsOfField() throws {
        let new = CodeComment(
            on   : "a",
            at   : CodeAnchor(path: "a.swift", lines: 1...1, baseHash: ""),
            in   : URL(filePath: "/tmp"),
            range: NSRange(location: 0, length: 1)
        )
        for (words, isEnabled) in [(" ", [true, false, false]), ("Why?", [true, true, true])] {
            new.words = words
            let buttons = buttons(on: new)
            #expect(buttons.map { $0.accessibilityLabel?() } == ["Cancel", "Add to Batch", "Send"])
            #expect(buttons.map { $0.isAccessibilityEnabled?() } == isEnabled)
        }
        let saved = try comment(.batched)
        comments.edit(saved)
        #expect(buttons(on: saved).map { $0.accessibilityLabel?() } == ["Cancel", "Save"])
    }

    @Test("What is deleted is out of the message with that, and one press sends all that is in it")
    func presses() throws {
        var sends = 0, removed: [CodeComment.ID] = []
        comments.onSendBatch = { sends += 1 }
        comments.onRemove    = { removed.append($0) }
        let (one, two) = (try comment(.batched), try comment(.batched))
        for comment in [one, two] { comments.add(comment) }
        let buttons = buttons(on: one)
        try #require(buttons.map { $0.accessibilityLabel?() } == ["Edit comment", "Delete comment", "Send All 2"])
        #expect(buttons[2].accessibilityPerformPress?() == true && sends == 1)
        #expect(buttons[1].accessibilityPerformPress?() == true && removed == [one.id])
        #expect(comments.all.map(\.id) == [two.id])
    }

    @Test("What a card says is read in every theme: on the card, on the ground of the person’s words, in the light over both, and on the button that sends", arguments: CoCoTheme.allCases, [ColorScheme.light, .dark])
    func contrast(theme: CoCoTheme, scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        func resolved(_ color: Color) -> Color.Resolved { color.resolve(in: environment) }
        let card = resolved(Color(theme.surfaceColorName))
        let lit  = resolved(Color(theme.accentColorName)).over(card, opacity: CommentHalo.strength)
        for ground in [card, lit].flatMap({ [$0, resolved(QuoteCardContent.secondGround).over($0)] }) {
            #expect(resolved(Color(ComposerBox.quietLabel)).over(ground).contrast(with: ground) >= 4.5)
            #expect(resolved(.primary).over(ground).contrast(with: ground) >= 4.5)
        }

        let button = EditorStyle(theme: theme, appearance: scheme, typography: .default).button
        let fill   = resolved(Color(nsColor: button.fill))
        #expect(resolved(Color(nsColor: button.ink)).contrast(with: fill) >= 4.5)
    }

    // MARK: While the agent is at it

    @Test("Dots hop and a light crosses the card while the agent is at it, and nothing moves once it is done or the card is out of sight")
    func moves() async throws {
        let comment = try comment(.asked)
        let card    = show(comment)
        func moving() -> [CommentMotionView] {
            window.layoutIfNeeded()
            return views(CommentMotionView.self, under: card).filter(\.isMoving)
        }
        try await wait { moving().count == 2 }
        comment.reply = "Because"
        try await wait { !views(TranscriptRowView.self, under: card).isEmpty }
        #expect(moving().count == 2)

        for stage in [CodeComment.Stage.answered, .stopped, .failed] {
            comment.stage = stage
            try await wait { views(CommentMotionView.self, under: card).isEmpty }
            comment.stage = .asked
            try await wait { moving().count == 2 }
        }

        // The dots go on saying it, for whoever looks next.
        comment.isInSight = false
        try await wait { moving().isEmpty }
        #expect(views(CommentDots.Row.self, under: card).count == 1)
        #expect(views(CommentHalo.Light.self, under: card).isEmpty)
        comment.isInSight = true
        try await wait { moving().count == 2 }
    }

    @Test("With less motion the dots stand still, and there is no light")
    func rests() throws {
        let card = show(try comment(.asked, reply: "Because"), reducesMotion: true)
        #expect(views(CommentDots.Row.self, under: card).map(\.isMoving) == [false])
        #expect(views(CommentHalo.Light.self, under: card).isEmpty)
    }

    @Test("A card is out of sight once it is scrolled away, its window is covered or it is in none, and in sight again after")
    func sight() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        document.comment()
        _ = try await settled(in: surface)
        let comment = try #require(comments.all.first)
        #expect(comment.isInSight)

        surface.reveal(line: 300, column: 1)
        #expect(!comment.isInSight)
        surface.reveal(line: 1, column: 1)
        #expect(comment.isInSight)

        cover(true)
        #expect(!comment.isInSight)
        cover(false)
        #expect(comment.isInSight)

        window.contentView = nil
        #expect(!comment.isInSight)
        place(surface)
        #expect(comment.isInSight)
    }

    // MARK: Ways to begin

    @Test("The button is beside the line under the pointer alone, and a click on it is the only one the numbers take")
    func gutter() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        let numbers = try #require(views(LineNumbers.self, in: surface).first)
        func isTaken(_ point: CGPoint) -> Bool {
            numbers.hitTest(numbers.superview?.convert(point, from: surface.canvas) ?? .zero) != nil
        }
        let button = CGPoint(x: numbers.frame.width - 18, y: 2.5 * Self.line)
        #expect(!isTaken(button))
        numbers.mouseMoved(with: try mouse(.mouseMoved, at: button, in: surface))
        #expect(isTaken(button))
        #expect(!isTaken(CGPoint(x: 4, y: button.y)) && !isTaken(CGPoint(x: button.x, y: button.y + Self.line)))

        // Off it, a click that began there is none.
        numbers.mouseUp(with: try mouse(.leftMouseUp, at: CGPoint(x: button.x, y: button.y + Self.line), in: surface))
        #expect(comments.all.isEmpty)
        numbers.mouseUp(with: try mouse(.leftMouseUp, at: button, in: surface))
        #expect(comments.all.map(\.anchor.lines) == [3...3])

        // All that is selected, where the line is one of that.
        surface.select(range(of: "line 2\nline 3\nline 4\n", in: document))
        numbers.mouseUp(with: try mouse(.leftMouseUp, at: button, in: surface))
        #expect(comments.all.map(\.anchor.lines) == [2...4])

        numbers.mouseExited(with: try mouse(.mouseMoved, at: button, in: surface))
        #expect(!isTaken(button))
    }

    @Test("A right click offers to comment on its line or on what is selected around it, after what any text offers")
    func menu() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder)
        func menu(at line: Int) throws -> NSMenu {
            let click = try mouse(.rightMouseDown, at: CGPoint(x: 80, y: (CGFloat(line) - 0.5) * Self.line), in: surface)
            let menu  = try #require(surface.canvas.menu(for: click))
            surface.canvas.willOpenMenu(menu, with: click)
            return menu
        }
        func choose(_ title: String, in menu: NSMenu) throws {
            menu.performActionForItem(at: try #require(menu.items.firstIndex { $0.title == title }))
        }

        #expect(try menu(at: 7).items.map(\.title) == ["Cut", "Copy", "Paste", "", "Comment on Line 7…"])
        surface.select(range(of: "line 2\nline 3\nline 4", in: document))
        let chosen = try menu(at: 3)
        #expect(chosen.items.last?.title == "Comment on Lines 2-4…")
        #expect(try menu(at: 5).items.last?.title == "Comment on Line 5…")
        try choose("Comment on Lines 2-4…", in: chosen)
        #expect(comments.all.map(\.anchor.lines) == [2...4])
        comments.all.first.map(comments.cancel)

        // And what an agent did there.
        document.activeAgent = { .claudeCode }
        try folder.write(Self.lines.replacing("line 3\n", with: "theirs 3\n").replacing("line 9\n", with: "theirs 9\n"), to: "Notes.swift")
        await document.save()
        window.layoutIfNeeded()
        let ours = try menu(at: 3)
        #expect(ours.items.suffix(4).map(\.title) == ["Comment on Lines 2-4…", "", "Undo Claude’s Change", "Keep Claude’s Change"])
        try choose("Undo Claude’s Change", in: ours)
        try await wait { document.offered.count == 1 }
        #expect(document.storage.string == Self.lines.replacing("line 9\n", with: "theirs 9\n"))

        // A menu stays open while others write, and its line can be gone by the time something is chosen.
        let late  = try menu(at: 14)
        let title = try #require(late.items.last?.title)
        #expect(title.hasPrefix("Comment on Line 1"))
        await document.save()
        try folder.write("line 1\n", to: "Notes.swift")
        await document.save()
        try #require(document.storage.string == "line 1\n")
        try choose(title, in: late)
        #expect(comments.all.isEmpty)
    }

    @Test("A file that is only looked at offers nothing of it")
    func previews() async throws {
        let folder = try ProjectFolder()
        let (document, surface) = try await open(in: folder, isPreview: true)
        let point = CGPoint(x: 80, y: 2.5 * Self.line)
        let click = try mouse(.rightMouseDown, at: point, in: surface)
        let menu  = try #require(surface.canvas.menu(for: click))
        surface.canvas.willOpenMenu(menu, with: click)
        #expect(menu.items.map(\.title) == ["Cut", "Copy", "Paste"])

        let numbers = try #require(views(LineNumbers.self, in: surface).first)
        let button  = CGPoint(x: numbers.frame.width - 18, y: point.y)
        numbers.mouseMoved(with: try mouse(.mouseMoved, at: button, in: surface))
        #expect(numbers.hitTest(numbers.superview?.convert(button, from: surface.canvas) ?? .zero) == nil)
        document.comment()
        #expect(comments.all.isEmpty)
    }

    @Test("The Edit menu has both, with the keys that are the person’s own")
    func commands() throws {
        func items(of menu: NSMenu) -> [NSMenuItem] { menu.items + menu.items.compactMap(\.submenu).flatMap(items) }
        let edit = try #require(NSApplication.shared.mainMenu?.items.compactMap(\.submenu).first { $0.title == "Edit" })
        for (action, key) in [(ShortcutAction.commentLines, "c"), (.undoAgentChange, "z")] {
            let item = try #require(items(of: edit).first { $0.title == action.title })
            #expect(item.keyEquivalent == key && item.keyEquivalentModifierMask == [.command, .option])
            #expect(!item.isEnabled)
        }
        // Nothing else in the menus has either.
        let all = NSApplication.shared.mainMenu.map(items) ?? []
        #expect(all.filter { ["c", "z"].contains($0.keyEquivalent) && $0.keyEquivalentModifierMask == [.command, .option] }.count == 2)
    }
}
#endif
