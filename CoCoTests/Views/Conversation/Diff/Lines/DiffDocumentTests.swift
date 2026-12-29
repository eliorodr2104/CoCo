import Foundation
import Testing
@testable import CoCo

struct DiffDocumentTests {

    private static let patch = """
        diff --git a/Sources/A.swift b/Sources/A.swift
        --- a/Sources/A.swift
        +++ b/Sources/A.swift
        @@ -1,3 +1,3 @@
         let a = 1
        -let b = 2
        +let b = 20
         let c = 3
        @@ -15,2 +15,4 @@ func last() {
         let o = 15
        +let p = 16

        +/* not closed
        """

    private let document = DiffDocument(
        path : "Sources/A.swift",
        patch: GitFilePatch.files(in: DiffDocumentTests.patch)["Sources/A.swift"] ?? GitFilePatch(lines: [])
    )

    private func range(of words: String) -> NSRange {
        (document.text as NSString).range(of: words)
    }

    @Test("What is left out has a line of its own, and each of several hunks has one to be reviewed on")
    func gaps() {
        #expect(document.lines.map(\.kind) == [.hunk, .context, .deletion, .addition, .context, .hunk, .context, .addition, .addition])
        #expect(document.lines[0].label == "Start of the file")
        #expect(document.hunks == [1 ..< 5, 6 ..< 9])
        #expect(document.lines[5].label == "11 unchanged lines  ·  func last() {")
        #expect(document.text == "\nlet a = 1\nlet b = 2\nlet b = 20\nlet c = 3\n\nlet o = 15\nlet p = 16\n/* not closed\n")
        #expect(document.tokens.contains { $0.kind == .keyword && $0.range == NSRange(location: 1, length: 3) })
    }

    @Test("A character's line, and the hunk around it")
    func places() {
        #expect(document.line(at: 0) == 0)
        #expect(document.line(at: range(of: "= 20").location) == 3)
        #expect(document.line(at: document.lines[5].range.location) == 5)
        #expect(document.hunk(around: 3) == 1 ..< 5)
        #expect(document.hunk(around: 7) == 6 ..< 9)
        #expect(document.hunk(around: 5) == nil)
    }

    @Test("Some words go as they are, lines of a kind as code, and others with their signs")
    func pieces() throws {
        let words = try #require(document.piece(of: range(of: "b = 20")))
        #expect(words.text == "b = 20")
        #expect(words.kind == .code(language: "swift", file: "Sources/A.swift:2"))

        let lines = try #require(document.piece(of: range(of: "p = 16\n/* not")))
        #expect(lines.text == "let p = 16\n/* not closed")
        #expect(lines.kind == .code(language: "swift", file: "Sources/A.swift:16-17"))

        let hunk = try #require(document.piece(of: document.range(of: 1 ..< 5), isWhole: true))
        #expect(hunk.text == " let a = 1\n-let b = 2\n+let b = 20\n let c = 3")
        #expect(hunk.kind == .code(language: "diff", file: "Sources/A.swift:1-3"))
        let again = try #require(document.piece(of: document.range(of: 1 ..< 5), isWhole: true))
        #expect(hunk.isBlock)
        #expect(hunk.isSame(as: again))

        // Over what is left out there is nothing to take.
        let across = try #require(document.piece(of: range(of: "3\n\nlet o")))
        #expect(across.text == "let c = 3\nlet o = 15")
        #expect(document.piece(of: NSRange(location: 3, length: 0)) == nil)
    }

    @Test("Windows line ends are not lines of their own")
    func carriageReturns() {
        let document = DiffDocument(path: "a.txt", patch: GitFilePatch(newFile: "one\r\ntwo\r\n"))
        #expect(document.text == "one\ntwo\n")
        #expect(document.lines.map(\.number) == [1, 2])
        #expect(document.hunks == [0 ..< 2])
    }
}
