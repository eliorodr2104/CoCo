import Foundation
import Testing
@testable import CoCo

struct FileReferenceTests {

    @Test("A file is read from every way agents write one", arguments: [
        ("file:///a/Foo%20Bar.swift#L42", "/a/Foo Bar.swift", 42, nil),
        ("/a/Foo.swift:42:7", "/a/Foo.swift", 42, 7),
        ("Views/Foo.swift#L3-L9", "Views/Foo.swift", 3, nil),
        ("./Makefile", "./Makefile", nil, nil),
        ("README.md", "README.md", nil, nil),
    ] as [(String, String, Int?, Int?)])
    func parsing(link: String, path: String, line: Int?, column: Int?) throws {
        let file = try #require(FileReference(link))
        #expect(file.path == path)
        #expect(file.line == line)
        #expect(file.column == column)
    }

    @Test("What could be a web address is no file", arguments: [
        "https://example.com/a.swift", "//example.com/a.swift", "mailto:a@b.c", "example.com", "example.com:80", "file://host/a.swift", "",
    ])
    func rejecting(link: String) {
        #expect(FileReference(link) == nil)
    }

    @Test("A relative path is in the thread's folder, and of nowhere without one")
    func places() throws {
        let file = try #require(FileReference("Views/Foo.swift:42"))
        #expect(file.url(in: URL(filePath: "/project"))?.path == "/project/Views/Foo.swift")
        #expect(file.url(in: nil) == nil)
        #expect(file.label(for: "Views/Foo.swift:42") == "Foo.swift")
        #expect(file.label(for: "the row") == "the row")
    }

    @Test("What opening would run is known, so it is only shown")
    func runnable() {
        #expect(FileReference.runs(URL(filePath: "/nowhere/setup.command")))
        #expect(FileReference.runs(URL(filePath: "/bin/ls")))
        #expect(!FileReference.runs(URL(filePath: "/nowhere/Foo.swift")))
        #expect(!FileReference.runs(URL(filePath: "/bin")))
    }
}
