import Foundation
import Testing
@testable import CoCo

/// What has a colour in the editor, beside what has one in the chat.
@Suite("Code reader")
struct CodeReaderTests {

    /// All that a SwiftUI view is made of.
    private nonisolated static let view = """
    import SwiftUI

    /// A row.
    @Observable
    final class Model { var count = 0x1F }

    struct Row: View {

        @State private var isOn = false
        @Environment(\\.colorScheme) private var scheme
        @Bindable var model: Model

        var body: some View {
            VStack(alignment: .leading, spacing: 12.5) {
                Text("Hello, \\(model.count)")
                    .font(.headline)
                    .foregroundStyle(isOn ? .primary : Color.red.opacity(0.5))
                    .glassEffect(.regular, in: .capsule)
                Label("Done", systemImage: "checkmark") // the end
                Button("Tap") { withAnimation(.smooth) { isOn.toggle() } }
                    .padding(.horizontal, 16)
                if #available(macOS 27, *) { HStack { Text(\"""
                    many
                    lines
                    \""") } }
            }
        }
    }
    """

    private func tokens(_ text: String, _ name: String) async -> [CodeToken] {
        await CodeReader.tokens(in: text, language: EditorLanguage(fileNamed: name), from: BundledGrammars())
    }

    private func words(_ text: String, _ name: String) async -> [String] {
        await tokens(text, name).map { "\($0.kind) \((text as NSString).substring(with: $0.range))" }
    }

    @Test("Code has the colours it has in the chat, with a grammar or without one", arguments: [
        ("a.swift", "swift", view),
        ("a.swift", "swift", "f(a, // b\n  in: \"c\", for: d)\nswitch e { case \"f\", \"g\" where h: i.default(\"j\") }"),
        ("a.swift", "swift", "a(\"/*\", \"*/\"); b(\"c\"/* d */)"),
        ("a.c", "c", "#include <a.h>\n/* one */ static int a = 'b'; // two\nchar *c = \"\\\"d\"; float e = 1.5f;\n"),
        ("a.h", "c", "POINTERS_BEGIN\nWARNING_OFF(\"-Wunused\")\nvoid* value;\n"),
        ("a.json", "json", "{ \"a\": [1, -2.5e3, true, null], \"b\" : \"c\\\"\", \"d\": {} }"),
        ("a.py", "python", "@one\ndef two(a: int = 3) -> str:\n    '''four'''\n    return f\"{a}\"  # five\n"),
        ("a.md", "markdown", "# One\n`two`\n```swift\nlet a = 3\n```\n"),
        ("a.m", "objc", "@interface A : NSObject\n@property NSString *b; // c\n@end\n"),
    ])
    func matchesTheChat(name: String, language: String, text: String) async {
        let found = await tokens(text, name)
        #expect(found == CodeTokenizer.tokens(in: text, language: language))
        #expect(!found.isEmpty)
    }

    @Test("Every part of a SwiftUI view has the colour of what it is")
    func swiftUI() async {
        let words = await words(Self.view, "Row.swift")
        for word in [
            "keyword @Observable", "keyword @State", "keyword @Environment", "keyword @Bindable", "keyword some", "keyword #available",
            "type View", "type VStack", "type HStack", "type Text", "type Label", "type Button", "type Color",
            "string \"Hello, \\(model.count)\"", "string \"checkmark\"", "number 12.5", "number 0x1F", "number 16",
            "comment /// A row.", "comment // the end",
        ] {
            #expect(words.contains(word), "\(word)")
        }
        // Modifiers and names of one's own are plain, as in the chat.
        for name in ["padding", "font", "foregroundStyle", "glassEffect", "in", "model", "isOn"] {
            #expect(!words.contains { $0.hasSuffix(" " + name) }, "\(name)")
        }
    }

    @Test("A grammar tells what only looks like a string or a comment, where the chat is taken in", arguments: [
        ("a.swift", "let a = /\"/; let b = 1 // c", ["keyword let", "string /\"/", "keyword let", "number 1", "comment // c"]),
        ("a.swift", "a(/:\\/\\/[^\\/]\\\\/, b: \"c\"); var d", ["string /:\\/\\/[^\\/]\\\\/", "string \"c\"", "keyword var"]),
        ("a.swift", "let a = #\"\\\"#; var b", ["keyword let", "string #\"\\\"#", "keyword var"]),
        ("a.swift", "let a = \"\\(b[\"//\"])\"; var c", ["keyword let", "string \"\\(b[\"//\"])\"", "keyword var"]),
        ("a.swift", "/* /* a */ b */ var c", ["comment /* /* a */ b */", "keyword var"]),
    ])
    func knowsBetter(name: String, text: String, expected: [String]) async {
        #expect(await words(text, name) == expected)
    }

    @Test("A quote that is not closed yet takes the rest of its line, and none of what is under it", arguments: ["a.swift", "a.c", "a.json"])
    func isBeingWritten(name: String) async {
        let start = name == "a.json" ? "{ \"a\": 1,\n" : "int a = 1;\n"
        let rest  = name == "a.json" ? "\"b\": 2,\n\"c\": \"d\" }\n" : "int b = 2;\nchar *c = \"d\"; // e\n"
        let whole = await tokens(start + "\n" + rest, name)
        let open  = await tokens(start + "\"\n" + rest, name)
        let under = (start as NSString).length + 1
        #expect(open.filter { $0.range.location > under }.map(\.kind) == whole.filter { $0.range.location >= under }.map(\.kind))
    }

    @Test("What is plain has no colours, and no text is too odd to be read")
    func anyText() async {
        #expect(await tokens("let a = \"b\" // 1", "a.txt").isEmpty)
        var chance = SeededGenerator(seed: 1)
        let pieces = ["\"", "\"\"\"", "'", "`", "/*", "*/", "// a", "/", "#", "\\", "\\(", ")", "{", "}", "a", "let", "1", ":", " ", "\n", "\r\n", "🚀"]
        let odd    = (0..<300).map { _ in (0..<12).map { _ in pieces.randomElement(using: &chance) ?? "" }.joined() }
        for name in ["a.swift", "a.c", "a.json", "a.md", "a.xyz"] {
            #expect(await tokens("", name).isEmpty)
            for text in ["\u{0}", "🚀\"🚀\"/*🚀", String(repeating: "{[(\"", count: 2_000)] + odd {
                var end = 0
                for token in await tokens(text, name) {
                    #expect(token.range.location >= end && token.range.length > 0 && token.range.upperBound <= text.utf16.count, "\(name) \(text.debugDescription)")
                    end = token.range.upperBound
                }
            }
        }
    }

    @Test("Three grammars come with the app, and any other language is asked for in vain")
    func bundled() async {
        for name in ["swift", "c", "h", "json"] { #expect(await BundledGrammars().grammar(for: name) != nil, "\(name)") }
        for name in ["", "cpp", "python", "Swift"] { #expect(await BundledGrammars().grammar(for: name) == nil, "\(name)") }
    }

    @Test("A grammar that comes from elsewhere is used as one of the app's own is")
    func otherGrammars() async {
        /// Has one for a language the app has none for: as another would, that is there only after a while.
        struct Later: EditorGrammarRegistry {

            func grammar(for language: String) async -> EditorGrammar? {
                await Task.yield()
                return language == "swiftinterface" ? await BundledGrammars().grammar(for: "swift") : nil
            }
        }
        let text  = "let a = /\"/"
        let found = await CodeReader.tokens(in: text, language: EditorLanguage(fileNamed: "a.swiftinterface"), from: Later())
        #expect(found.map(\.range) == [NSRange(location: 8, length: 3)])
    }
}
