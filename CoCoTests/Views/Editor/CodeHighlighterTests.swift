#if os(macOS)
import AppKit
import Testing
@testable import CoCo

/// What knows the colours of a text that goes on changing, without the editor around it.
@MainActor
@Suite("Code highlighter", .serialized, .timeLimit(.minutes(1)))
struct CodeHighlighterTests {

    /// A text whose highlighter hears of every edit, as in the editor.
    @MainActor
    private final class Page {

        let storage: NSTextStorage
        let reader : CodeHighlighter
        /// Where the colours were said to be others.
        var changes: [NSRange] = []

        private let language: EditorLanguage

        init(_ text: String, _ name: String = "a.swift") {
            storage  = NSTextStorage(string: text)
            language = EditorLanguage(fileNamed: name)
            reader   = CodeHighlighter(storage: storage, language: language, grammars: BundledGrammars())
            reader.onChange = { [weak self] in self?.changes.append($0) }
        }

        func replace(_ range: NSRange, with text: String) {
            storage.replaceCharacters(in: range, with: text)
            reader.follow(over: NSRange(location: range.location, length: (text as NSString).length), by: (text as NSString).length - range.length)
        }

        /// Those of the text as it is now.
        func right() async -> [CodeToken] {
            await CodeReader.tokens(in: storage.string, language: language, from: BundledGrammars())
        }

        /// Until they are, for as long as that may take.
        func settle() async throws {
            let right = await right()
            while reader.tokens != right { try await Task.sleep(for: .milliseconds(1)) }
        }

        func words(in range: NSRange? = nil) -> [String] {
            reader.tokens(in: range ?? NSRange(location: 0, length: storage.length)).map {
                "\($0.kind) \(storage.mutableString.substring(with: $0.range))"
            }
        }
    }

    private static let sample = "func one() {\n    let two = \"three\" // four\n}\n"

    @Test("The colours are those of the text as it is, whatever was written at once or in quick succession", arguments: [
        ("a.swift", 40), ("a.swift", 2_000), ("a.md", 20), ("a.c", 300),
    ])
    func followsEdits(name: String, blocks: Int) async throws {
        let pieces = [Self.sample, "\"", "/*", "*/\n", "let ", "x", "\n", "# a\n", "```swift\n"]
        let page   = Page(String(repeating: Self.sample, count: blocks), name)
        var chance = SeededGenerator(seed: UInt64(blocks))
        for turn in 0..<12 {
            for _ in 0..<Int.random(in: 1...30, using: &chance) {
                let place = Int.random(in: 0...page.storage.length, using: &chance)
                let gone  = Int.random(in: 0...min(60, page.storage.length - place), using: &chance)
                page.replace(NSRange(location: place, length: gone), with: try #require(pieces.randomElement(using: &chance)))
                // At every moment they are in the text, in order, and none in another.
                var end = 0
                for token in page.reader.tokens {
                    #expect(token.range.location >= end && token.range.length > 0)
                    end = token.range.upperBound
                }
                #expect(end <= page.storage.length)
            }
            if turn % 3 == 0 { try await Task.sleep(for: .milliseconds(Int.random(in: 0...20, using: &chance))) }
        }
        try await page.settle()
    }

    @Test("Until it is read again, each word keeps its colour, and what is typed at the end of one has it at once")
    func goesAlong() async throws {
        let page = Page("let a = \"b\" // c\nlet d = 1\n")
        try await page.settle()
        #expect(page.words() == ["keyword let", "string \"b\"", "comment // c", "keyword let", "number 1"])

        // A comment goes on with anything, a word with letters.
        page.replace(NSRange(location: 16, length: 0), with: "! ")
        #expect(page.words() == ["keyword let", "string \"b\"", "comment // c! ", "keyword let", "number 1"])
        page.replace(NSRange(location: 0, length: 0), with: "x ")
        page.replace(NSRange(location: 5, length: 0), with: " ")
        #expect(page.words() == ["keyword let", "string \"b\"", "comment // c! ", "keyword let", "number 1"])
        page.replace(NSRange(location: page.storage.length - 1, length: 0), with: "2")
        #expect(page.words().last == "number 12")
        // What comes from elsewhere has no colour of what it takes the place of.
        page.replace(NSRange(location: 2, length: 3), with: "// one\nvar two = 3; let")
        #expect(page.words(in: NSRange(location: 2, length: 24)).isEmpty)
        #expect(page.words().contains("string \"b\""))
        page.replace(NSRange(location: 0, length: page.storage.length), with: "")
        #expect(page.reader.tokens.isEmpty)
        try await page.settle()
    }

    @Test("It says where colours are others than before, and nothing where none are")
    func tellsWhere() async throws {
        let page = Page("let a = 1\nlet b = 2\nlet c = 3\n")
        try await page.settle()
        #expect(page.changes == [NSRange(location: 0, length: 29)])

        page.changes = []
        page.replace(NSRange(location: 10, length: 0), with: "//")
        try await page.settle()
        #expect(page.changes == [NSRange(location: 10, length: 11)])

        page.changes = []
        page.replace(NSRange(location: 6, length: 0), with: "  ")
        for _ in 0..<50 { try await Task.sleep(for: .milliseconds(1)) }
        #expect(page.changes.isEmpty)
    }

    @Test("Only those of a part are looked for there, also when one is longer than it")
    func looksInPart() async throws {
        let page = Page("let a\n/* one\ntwo\nthree */ let b\n")
        try await page.settle()
        #expect(page.words(in: NSRange(location: 13, length: 3)) == ["comment /* one\ntwo\nthree */"])
        #expect(page.words(in: NSRange(location: 5, length: 1)).isEmpty)
        #expect(page.words(in: NSRange(location: 27, length: 4)) == ["keyword let"])
    }

    @Test("A thousand edits at once are read together, not one after the other")
    func readsTogether() async throws {
        let page = Page(String(repeating: Self.sample, count: 2_000))
        try await page.settle()
        let time = ContinuousClock().measure {
            for index in (0..<1_000).reversed() { page.replace(NSRange(location: index * 46, length: 0), with: "a") }
        }
        #expect(time < .seconds(4))
        try await page.settle()
    }
}
#endif
