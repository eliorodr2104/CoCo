import AppKit
import CryptoKit
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Comments on the lines of a file")
struct CodeCommentsTests {

    nonisolated private static let text = """
    func total(of items: [Item]) -> Int {
        let sum = items.map(\\.price).reduce(0, +)
        return sum * rate
    }

    let rate = 3

    """

    /// A file of a project in the editor, whose comments can be sent.
    private final class Bench {

        let project : ProjectFolder
        let comments = CodeComments()
        let surface : StubSurface
        private(set) var document: EditorDocument

        private(set) var sent   : [[MessageQuote]] = []
        private(set) var batched: [MessageQuote] = []
        private(set) var removed: [UUID] = []

        init(_ text: String = CodeCommentsTests.text, isPreview: Bool = false) async throws {
            project  = try ProjectFolder(["Sources/App/Total.swift": text])
            document = EditorDocument(
                url      : project.url("Sources/App/Total.swift"),
                folder   : project.root,
                files    : EditorFileStore(),
                isPreview: isPreview,
                comments : comments
            )
            surface  = StubSurface(document.storage)
            comments.onSend   = { [weak self] in self?.sent.append($0) }
            comments.onBatch  = { [weak self] in self?.batched.append($0) }
            comments.onRemove = { [weak self] in self?.removed.append($0) }
            await document.open()
            try #require(document.phase == .open)
            document.attach(surface)
        }

        var shown: String { document.storage.string }

        func range(of words: String) -> NSRange { (shown as NSString).range(of: words) }

        func type(_ text: String, over words: String) {
            document.storage.replaceCharacters(in: range(of: words), with: text)
        }

        /// Writes something of the lines with these words.
        func comment(on words: String, _ note: String) throws -> CodeComment {
            document.comment(on: range(of: words))
            let comment = try #require(comments.all.last)
            comment.words = note
            return comment
        }

        /// The file is closed, written by somebody, and opened again.
        func reopen(with text: String) async throws {
            try project.write(text, to: "Sources/App/Total.swift")
            document = EditorDocument(url: document.url, folder: project.root, files: EditorFileStore(), comments: comments)
            await document.open()
        }

        func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(10)
            while !isDone() {
                try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
                try await Task.sleep(for: .milliseconds(10))
            }
        }

        /// What the comment says of its place, once that was looked for.
        func settle() async { await document.placeComments() }
    }

    // MARK: Writing one

    @Test("A comment is on whole lines, those with something selected in them, and takes the keyboard")
    func begins() async throws {
        let bench = try await Bench()
        bench.surface.selection = NSRange(location: bench.range(of: "sum = items").location, length: 45)
        bench.document.comment()
        let comment = try #require(bench.comments.all.first)
        #expect(comment.code == "    let sum = items.map(\\.price).reduce(0, +)\n    return sum * rate")
        #expect(comment.anchor.lines == 2...3)
        #expect(comment.anchor.path == "Sources/App/Total.swift")
        #expect(comment.isWriting && comment.stage == .new)
        #expect(comment.focusRequest == 1)
        #expect(bench.document.placedComments.map(\.comment.id) == [comment.id])
        #expect(bench.surface.shown == comment.range)
        #expect(bench.surface.cardsShown > 0)
    }

    @Test("The empty line at the end can be commented on too")
    func lastLine() async throws {
        let bench = try await Bench()
        bench.document.comment(on: NSRange(location: bench.document.storage.length, length: 0))
        #expect(bench.comments.all.first?.anchor.lines == 7...7)
        #expect(bench.comments.all.first?.code == "")
    }

    @Test("On the same lines it is gone on with; one begun elsewhere without a word gives way, and one with words does not")
    func doesNotPileUp() async throws {
        let bench = try await Bench()
        bench.document.comment(on: bench.range(of: "return"))
        bench.document.comment(on: bench.range(of: "sum * rate"))
        #expect(bench.comments.all.map(\.focusRequest) == [2])

        bench.document.comment(on: bench.range(of: "let rate"))
        #expect(bench.comments.all.map(\.anchor.lines) == [6...6])
        bench.comments.all[0].words = "Why three?"
        bench.document.comment(on: bench.range(of: "return"))
        #expect(bench.comments.all.map(\.anchor.lines) == [6...6, 3...3])
    }

    @Test("A file that is only looked at takes none")
    func notInPreviews() async throws {
        let bench = try await Bench(isPreview: true)
        bench.document.comment()
        #expect(bench.comments.all.isEmpty)
        #expect(!bench.document.takesComments)
    }

    @Test("Esc on a new one leaves nothing, and on one that is with a message what was written before")
    func cancels() async throws {
        let bench = try await Bench()
        let new   = try bench.comment(on: "return", "Why?")
        bench.comments.cancel(new)
        #expect(bench.comments.all.isEmpty)

        let known = try bench.comment(on: "return", "Why?")
        await bench.comments.batch(known)
        bench.comments.edit(known)
        #expect(known.words == "Why?" && known.isWriting)
        known.words = "What for?"
        bench.comments.cancel(known)
        #expect(known.note == "Why?" && !known.isWriting)
        #expect(bench.comments.all.count == 1)
    }

    @Test("It is sent once however often the key is pressed, and not without a word")
    func sendsOnce() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "return", " \n")
        await bench.comments.send(comment)
        #expect(bench.sent.isEmpty && comment.isWriting)

        comment.words = " Why not the sum? "
        async let first: Void  = bench.comments.send(comment)
        async let second: Void = bench.comments.send(comment)
        _ = await (first, second)
        #expect(bench.sent.count == 1)
        let quote = try #require(bench.sent.first?.first)
        #expect(quote.id == comment.id)
        #expect(quote.text == "    return sum * rate")
        #expect(quote.note == "Why not the sum?")
        #expect(quote.anchor?.lines == 3...3)
        #expect(quote.anchor?.baseHash == Self.hash(of: Self.text))
        #expect(!comment.isWriting)
    }

    private static func hash(of text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Its lines

    @Test("It goes along with its lines, and the message it is in is told")
    func drifts() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "return sum", "Why?")
        await bench.comments.batch(comment)
        #expect(bench.batched.map { $0.anchor?.lines } == [3...3])

        bench.type("import Foundation\n\nfunc total", over: "func total")
        // At once with what is on screen, and in a moment with what it says of itself.
        #expect(comment.range == (bench.shown as NSString).lineRange(for: bench.range(of: "return sum")))
        #expect(comment.anchor.lines == 3...3)
        try await bench.wait { comment.anchor.lines == 5...5 }
        #expect(comment.anchor.baseHash == Self.hash(of: bench.shown))
        #expect(!comment.anchor.isOutdated)
        #expect(bench.batched.last == comment.quote)

        // What is typed in the line is what the message has of it.
        bench.type("sum * 2 * rate", over: "sum * rate")
        await bench.settle()
        #expect(comment.quote.text == "    return sum * 2 * rate")
        #expect(comment.code == "    return sum * rate")
        #expect(bench.batched.last == comment.quote)

        // Below it, nothing is another.
        let told = bench.batched.count
        bench.type("let rate = 4", over: "let rate = 3")
        await bench.settle()
        #expect(comment.anchor.lines == 5...5)
        #expect(bench.batched.count == told + 1)
        #expect(comment.quote.text == "    return sum * 2 * rate")
    }

    @Test("Once most of its lines are gone it is outdated, and keeps what they said and where they were")
    func outdates() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "return sum", "Why?")
        await bench.settle()
        let valid = comment.anchor

        let line = (bench.shown as NSString).lineRange(for: bench.range(of: "return sum"))
        bench.document.storage.replaceCharacters(in: line, with: "    sum.applying(tax)\n")
        await bench.settle()
        #expect(comment.anchor.isOutdated)
        #expect(comment.anchor.lines == valid.lines && comment.anchor.baseHash == valid.baseHash)
        #expect(comment.quote.text == "    return sum * rate")

        // As ⌘Z does it.
        bench.type("    return sum * rate\n", over: "    sum.applying(tax)\n")
        await bench.settle()
        #expect(comment.anchor == valid)
    }

    @Test("Deleted lines leave it at their place, and once they are back it is on them")
    func survivesDeletion() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "    let sum", "Why?")
        let line    = try #require(comment.range)
        let words   = (bench.shown as NSString).substring(with: line)
        bench.document.storage.replaceCharacters(in: line, with: "")
        await bench.settle()
        #expect(comment.anchor.isOutdated)
        #expect(comment.range == NSRange(location: line.location, length: 0))

        bench.document.storage.replaceCharacters(in: NSRange(location: line.location, length: 0), with: words)
        await bench.settle()
        #expect(!comment.anchor.isOutdated)
        #expect(comment.range == line)
    }

    @Test("An agent that writes the file anew takes it along")
    func followsAgents() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "return sum", "Why?")
        try bench.project.write("import Foundation\n\n" + Self.text.replacing("sum * rate", with: "sum * rate / 100"), to: "Sources/App/Total.swift")
        await bench.document.save()
        try await bench.wait { comment.anchor.lines == 5...5 }
        #expect(!comment.anchor.isOutdated)
        #expect(comment.quote.text == "    return sum * rate / 100")
    }

    @Test("Closed and opened again, the file has its comments where the lines are by then")
    func reopens() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "return sum", "Why?")
        let other   = try bench.comment(on: "let rate", "Three?")
        await bench.comments.batch(comment)
        await bench.comments.batch(other)
        try await bench.reopen(with: "// One\n// Two\n" + Self.text.replacing("let rate = 3\n", with: ""))
        try await bench.wait { comment.anchor.lines == 5...5 }
        #expect(bench.document.placedComments.count == 2)
        #expect(!comment.anchor.isOutdated)
        #expect(other.anchor.isOutdated)
        #expect(other.anchor.lines == 6...6)
    }

    @Test("Other files, and the same path in other projects, show nothing of it")
    func keepsToItsFile() async throws {
        let bench = try await Bench()
        _ = try bench.comment(on: "return sum", "Why?")
        let other = try ProjectFolder(["Sources/App/Total.swift": Self.text, "Total.swift": Self.text])
        for (path, folder) in [("Sources/App/Total.swift", other.root), ("Total.swift", other.root)] {
            let document = EditorDocument(url: other.url(path), folder: folder, files: EditorFileStore(), comments: bench.comments)
            await document.open()
            #expect(document.placedComments.isEmpty)
        }
    }

    // MARK: Messages

    @Test("What is in the messages that are not sent is here, and what is taken out of them is not")
    func follows() async throws {
        let bench  = try await Bench()
        let anchor = CodeAnchor(path: "Sources/App/Total.swift", lines: 3...3, baseHash: "")
        let quotes = ["One", "Two"].map { MessageQuote(id: UUID(), on: "    return sum * rate", at: anchor, note: $0) }
        let words  = MessageQuote(messageID: UUID(), authorID: nil, text: "A passage")

        // As after a launch, with a draft that was saved.
        bench.comments.follow(drafted: [words, quotes[0]], waiting: [quotes[1]], in: bench.project.root)
        #expect(bench.comments.all.map(\.stage) == [.batched, .waiting])
        try await bench.wait { bench.document.placedComments.count == 2 }

        bench.comments.follow(drafted: [quotes[1].with(note: "Three")], waiting: [], in: bench.project.root)
        #expect(bench.comments.all.map(\.note) == ["Three"])
        #expect(bench.comments.all.map(\.stage) == [.batched])

        let comment = try #require(bench.comments.all.first)
        bench.comments.remove(comment)
        #expect(bench.removed == [quotes[1].id])
        #expect(bench.comments.all.isEmpty)
        #expect(bench.document.placedComments.isEmpty)
    }

    @Test("Without a folder there is nothing to show it on, and one being written is nobody's to take away")
    func followsOnlyItsOwn() async throws {
        let bench = try await Bench()
        let new   = try bench.comment(on: "return", "Why?")
        let quote = MessageQuote(id: UUID(), on: "a", at: CodeAnchor(path: "a", lines: 1...1, baseHash: ""), note: "b")
        bench.comments.follow(drafted: [quote], waiting: [], in: nil)
        #expect(bench.comments.all.map(\.id) == [new.id])
    }

    @Test("An answer is heard as it comes, and is over with its turn alone")
    func hears() async throws {
        let bench   = try await Bench()
        let comment = try bench.comment(on: "return sum", "Why?")
        await bench.comments.send(comment)
        let turn    = ConversationTurn(conversationID: UUID(), provider: .claudeCode)
        let sent    = UUID()
        bench.comments.begin([comment.quote], in: turn, of: bench.project.root)
        bench.comments.note(sent, with: [comment.quote])
        #expect(comment.isAnswering && comment.reply == nil && comment.messageID == sent && comment.provider == .claudeCode)

        let message = UUID()
        bench.comments.hear("Be", in: message, of: UUID(), goesOn: true)
        #expect(comment.reply == nil)
        bench.comments.hear("Because", in: message, of: turn.id, goesOn: true)
        #expect(comment.reply == "Because" && comment.messageID == message)
        bench.comments.end(UUID(), as: .failed)
        #expect(comment.isAnswering)
        bench.comments.end(turn.id, as: .answered)
        #expect(comment.stage == .answered)
        bench.comments.hear("Because of", in: message, of: turn.id, goesOn: true)
        #expect(comment.reply == "Because")

        bench.comments.forget(UUID())
        #expect(bench.comments.all.count == 1)
        bench.comments.forget(turn.conversationID)
        #expect(bench.comments.all.isEmpty)
    }
}
