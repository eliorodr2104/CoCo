import Foundation
import Testing
@testable import CoCo

struct CodeFenceInfoTests {

    @Test("A fence says its language, and the file only when there is one", arguments: [
        ("swift", "swift", nil),
        ("swift Views/Row.swift", "swift", "Views/Row.swift"),
        ("swift:Views/Row.swift", "swift", "Views/Row.swift"),
        ("swift title=\"Row.swift\"", "swift", "Row.swift"),
        ("ts {1,3}", "ts", nil),
        ("ts showLineNumbers", "ts", nil),
        (nil, nil, nil),
    ] as [(String?, String?, String?)])
    func parsing(info: String?, language: String?, file: String?) {
        #expect(CodeFenceInfo(info).language == language)
        #expect(CodeFenceInfo(info).file == file)
    }

    @Test("A shell colours the names of commands and their flags")
    func shell() {
        let source = "# run\nswift test --filter A | tail -n 1"
        let words  = CodeTokenizer.tokens(in: source, language: "bash").map {
            ((source as NSString).substring(with: $0.range), $0.kind)
        }
        #expect(words.filter { $0.1 == .keyword }.map(\.0) == ["swift", "tail"])
        #expect(words.filter { $0.1 == .type }.map(\.0) == ["--filter", "-n"])
    }
}
