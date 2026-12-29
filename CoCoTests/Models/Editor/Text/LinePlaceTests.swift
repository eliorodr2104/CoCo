import Testing
@testable import CoCo

@Suite("A line that is asked for")
struct LinePlaceTests {

    @Test("A line is read, with a column behind a colon", arguments: [
        ("42", 42, nil), (" 7 ", 7, nil), ("42:", 42, nil), ("42:7", 42, 7),
    ] as [(String, Int, Int?)])
    func reads(words: String, line: Int, column: Int?) {
        let place = LinePlace(words)
        #expect(place?.line == line && place?.column == column)
    }

    @Test("What is no line is refused", arguments: ["", "0", "-3", "a", "4:0", "4:b", "1:2:3", ":5", "99999999999999999999"])
    func refuses(words: String) {
        #expect(LinePlace(words) == nil)
    }

    @Test("Lines are counted as a person does, with what each begins with")
    func counts() {
        #expect(TextLines("").lineCount == 1 && TextLines("a").lineCount == 1 && TextLines("a\n").lineCount == 2)

        let lines = TextLines("one\n    two\n" + String(repeating: "x", count: 500))
        #expect(lines.lineCount == 3)
        #expect(lines.beginning(of: 2) == "two")
        #expect(lines.beginning(of: 3).count == 200)
        #expect(lines.beginning(of: 0).isEmpty && lines.beginning(of: 4).isEmpty)
    }
}
