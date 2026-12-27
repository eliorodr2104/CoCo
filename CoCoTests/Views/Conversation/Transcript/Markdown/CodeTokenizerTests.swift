import Foundation
import Testing
@testable import CoCo

@Suite("Code tokenizer")
struct CodeTokenizerTests {

    private func words(_ source: String, _ language: String) -> [String] {
        CodeTokenizer.tokens(in: source, language: language).map { "\($0.kind) \((source as NSString).substring(with: $0.range))" }
    }

    @Test("In Markdown only headings, code and comments have a colour, and a block of code has its language's")
    func markdown() {
        let source = """
        # One

        Don't say "two" for 3 things, #4 or `let five`.
        <!-- six -->
          ## Seven
        ```swift Row.swift
        let eight = "nine" // `ten`
        # eleven
        ```
        `twelve
        """
        #expect(words(source, "markdown") == [
            "keyword # One", "string `let five`", "comment <!-- six -->", "keyword ## Seven", "comment ```swift Row.swift",
            "keyword let", "string \"nine\"", "comment // `ten`", "comment ```",
        ])
        #expect(words(source, "md") == words(source, "markdown"))
    }

    @Test("A block that is not closed yet goes on to the end, and one in a longer fence may show another")
    func fences() {
        #expect(words("```json\n{\"a\": 1", "md") == ["comment ```json", "type \"a\"", "number 1"])
        #expect(words("````md\n```c\nint a;\n```\n````\n# b", "md") == [
            "comment ````md", "comment ```c", "type int", "comment ```", "comment ````", "keyword # b",
        ])
    }

    @Test("It never looks at a text much more than once, whatever that is made of", arguments: [
        "a `b ``c ```d ", "# a\n- # b\n", "```md\n````md\n", "- - - - - -", "<!-- ` ``` \n``` a\n",
        (1...60).reversed().map { String(repeating: "`", count: $0) + " " }.joined() + "\n",
        "(in" + String(repeating: " \n", count: 99) + "name ", ",for in for, in", "private(set get set ",
    ])
    func isLinear(piece: String) {
        let text = String(repeating: piece, count: 20_000 / piece.utf16.count)
        for language in ["markdown", "swift"] {
            #expect(CodeTokenizer.scan(text, language: language).inspected < 4 * text.utf16.count, "\(language)")
        }
    }

    @Test("A word of Swift that can also be a name has the colour of a keyword only where it is one", arguments: [
        // The label of an argument, a member, and one in backticks.
        (".glass(.regular, in: a).font(design: .default)", []),
        ("f(a, // b\n  in   : c)", ["comment // b"]),
        ("func f(for item: Item, in b: some View)", ["keyword func", "type Item", "keyword some", "type View"]),
        ("a.first(where: { b in b.open() }) as? C", ["keyword in", "keyword as", "type C"]),
        ("a.async { }; let `default` = b[c, default: 0]", ["keyword let", "number 0"]),
        // Not what is one all the same in such a place.
        ("a.init(b.self, nil: true ? c : d)", ["keyword init", "keyword self", "keyword nil", "keyword true"]),
        ("if a, let b: C = d {}", ["keyword if", "keyword let", "type C"]),
        ("case is A, is B: 0...\nif a {}", ["keyword case", "keyword is", "type A", "keyword is", "type B", "number 0", "keyword if"]),
        ("(try await a, b)\ndefault: c", ["keyword try", "keyword await", "keyword default"]),
        // A modifier has something to modify.
        ("open func open() { open(package) }", ["keyword open", "keyword func"]),
        ("let package = Package(some: a)", ["keyword let", "type Package"]),
        // An accessor of a property, and no other word like it.
        ("private(set) lazy var a: B { get set }", [
            "keyword private", "keyword set", "keyword lazy", "keyword var", "type B", "keyword get", "keyword set",
        ]),
        ("{ get { a } set { b(set) } }", ["keyword get", "keyword set"]),
        ("B(get: { a }, set: { set = $0 }); for a in set { get($1) }", ["type B", "keyword for", "keyword in"]),
    ])
    func names(source: String, expected: [String]) {
        #expect(words(source, "swift") == expected)
    }

    @Test("In other languages a keyword is one wherever it is")
    func otherNames() {
        #expect(words("a.default(in: get)", "javascript") == ["keyword default", "keyword in", "keyword get"])
    }

    @Test("Metal is read as the C it is")
    func metal() {
        #expect(words("float4 a; // b", "metal") == words("float4 a; // b", "c"))
        #expect(words("return 1;", "metal") == ["keyword return", "number 1"])
    }
}
