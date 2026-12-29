import Testing
@testable import CoCo

@Suite("Editor language")
struct EditorLanguageTests {

    @Test("A file's name tells its language, or the first line what runs it", arguments: [
        ("View.swift", "", "swift"), ("main.c", "", "c"), ("Package.resolved", "", "json"), ("project.xcproj", "", "json"),
        ("Makefile", "", "make"), (".zshrc", "", "zsh"), (".gitignore", "", "gitignore"), ("a.B.TS", "", "ts"),
        ("run", "#!/bin/zsh -e\n", "zsh"), ("run", "#!/usr/bin/env -S python3 -u\n", "python3"), ("run", "#!\n", ""),
        // What the name says goes before what is in it.
        ("notes.txt", "#!/bin/zsh\n", "txt"), ("README", "Read me\n", ""), ("LICENSE", "", ""),
    ])
    func isTold(name: String, start: String, tag: String) {
        #expect(EditorLanguage(fileNamed: name, startingWith: start).tag == tag)
    }

    @Test("Words are no code, and a language nobody knows of still has comments, strings and numbers", arguments: [
        ("a.swift", false, true, false), ("a.md", false, false, false), ("a.txt", true, false, false),
        ("a", true, false, false), ("a.log", true, false, false), ("a.xyz", false, true, true), ("Makefile", false, true, true),
    ])
    func isWhat(name: String, isPlain: Bool, isCode: Bool, isBasic: Bool) {
        let language = EditorLanguage(fileNamed: name)
        #expect((language.isPlain, language.isCode, language.isBasic) == (isPlain, isCode, isBasic))
    }

    @Test("A line is made a comment as its language has them", arguments: [
        ("a.swift", "//", ""), ("a.py", "#", ""), ("Makefile", "#", ""), ("a.toml", "#", ""), ("a.sql", "--", ""),
        ("a.html", "<!--", "-->"), ("a.md", "<!--", "-->"), ("a.css", "/*", "*/"), ("a.xyz", "//", ""), ("a.txt", "", ""),
    ])
    func comments(name: String, open: String, close: String) {
        #expect(EditorLanguage(fileNamed: name).commentMarks == (open, close))
    }

    @Test("What is under a colon is moved in where that is how blocks are made")
    func colons() {
        #expect(["a.py", "a.yml", "a.yaml"].allSatisfy { EditorLanguage(fileNamed: $0).opensBlocksWithColon })
        #expect(!EditorLanguage(fileNamed: "a.swift").opensBlocksWithColon)
    }
}
