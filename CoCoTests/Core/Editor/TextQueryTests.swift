import Foundation
import Testing
@testable import CoCo

@Suite("Text query")
struct TextQueryTests {

    private func words(_ query: TextQuery, in text: String) async -> [String]? {
        await query.places(in: text)?.map { (text as NSString).substring(with: $0) }
    }

    private func replacing(_ query: TextQuery, with replacement: String, in text: String) async -> String {
        let changed = NSMutableString(string: text)
        for edit in await query.edits(in: text, putting: replacement).reversed() {
            changed.replaceCharacters(in: edit.range, with: edit.text)
        }
        return changed as String
    }

    @Test("Words are found as they are written, whatever they mean in a pattern")
    func finds() async {
        let text = "a.b(c) A.B(C) 👩🏽‍💻 a.b(c) axb"
        #expect(await words(TextQuery(words: "a.b(c)"), in: text) == ["a.b(c)", "A.B(C)", "a.b(c)"])
        #expect(await words(TextQuery(words: "a.b(c)", matchesCase: true), in: text) == ["a.b(c)", "a.b(c)"])
        #expect(await TextQuery(words: "axb").places(in: text) == [(text as NSString).range(of: "axb")])
        #expect(await TextQuery().places(in: text) == [])
        #expect(await TextQuery(words: "nothing").places(in: text) == [])
    }

    @Test("A pattern is read line by line, and says when it can not be read")
    func reads() async {
        let text = "let a = 1\nlet bc = 23\n"
        #expect(await words(TextQuery(words: "^let \\w+", isPattern: true), in: text) == ["let a", "let bc"])
        #expect(await words(TextQuery(words: ".*", isPattern: true), in: text) == ["let a = 1", "let bc = 23"])
        // What is nowhere can not be shown.
        #expect(await TextQuery(words: "^", isPattern: true).places(in: text) == [])
        #expect(await TextQuery(words: "(let", isPattern: true).places(in: text) == nil)
        #expect(await TextQuery(words: "(let", isPattern: true).edits(in: text, putting: "x") == [])
    }

    @Test("What takes their place has the pattern's groups in it, and is taken as it is otherwise")
    func replaces() async {
        let text = "let a = 1\nlet bc = 23\n"
        let pattern = TextQuery(words: "let (\\w+) = (\\d+)", isPattern: true)
        #expect(await replacing(pattern, with: "var $1: Int = $2", in: text) == "var a: Int = 1\nvar bc: Int = 23\n")
        #expect(await replacing(TextQuery(words: "let"), with: "$1\\n", in: text) == "$1\\n a = 1\n$1\\n bc = 23\n")
        #expect(await replacing(TextQuery(words: "let "), with: "", in: text) == "a = 1\nbc = 23\n")
    }

    @Test("One place is replaced only while the words are still there, and by all that is around it")
    func replacesOne() {
        let text  = "foobar foo"
        let query = TextQuery(words: "foo(?=bar)", isPattern: true)
        #expect(query.edit(at: NSRange(location: 0, length: 3), in: text, putting: "x") == TextEdit(range: NSRange(location: 0, length: 3), text: "x"))
        #expect(query.edit(at: NSRange(location: 7, length: 3), in: text, putting: "x") == nil)
        #expect(TextQuery(words: "foo").edit(at: NSRange(location: 1, length: 3), in: text, putting: "x") == nil)
        #expect(TextQuery(words: "foo").edit(at: NSRange(location: 9, length: 3), in: text, putting: "x") == nil)
        #expect(TextQuery().edit(at: NSRange(location: 0, length: 3), in: text, putting: "x") == nil)
    }

    @Test("A pattern without an end stops when nobody waits for it any longer", .timeLimit(.minutes(1)))
    func stops() async throws {
        let text = String(repeating: "a", count: 40) + "b"
        let look = Task { await TextQuery(words: "(a+)+c", isPattern: true).places(in: text) }
        try await Task.sleep(for: .milliseconds(200))
        look.cancel()
        let clock = ContinuousClock.now
        _ = await look.value
        #expect(ContinuousClock.now - clock < .seconds(2))
    }
}
