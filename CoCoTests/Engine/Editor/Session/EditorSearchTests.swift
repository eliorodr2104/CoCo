import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Editor search", .timeLimit(.minutes(1)))
struct EditorSearchTests {

    private nonisolated static let text = "let aa = 1\nlet bb = aa\nlet cc = aa + bb\n"

    private struct Bench {

        let project : ProjectFolder
        let document: EditorDocument
        let surface : StubSurface

        var search: EditorSearch { document.search }
        var shown : String { document.storage.string }

        /// What is selected, by the words before it too: the same words are in more places than one.
        var place: String { (shown as NSString).substring(to: surface.selection.upperBound) }

        init(_ text: String = EditorSearchTests.text, isPreview: Bool = false) async throws {
            project  = try ProjectFolder(["a.swift": text])
            document = EditorDocument(url: project.url("a.swift"), folder: project.root, files: EditorFileStore(), isPreview: isPreview)
            await document.open()
            surface = StubSurface(document.storage)
            document.attach(surface)
        }

        func look(for words: String, isPattern: Bool = false, matchesCase: Bool = false) async throws {
            search.open()
            search.query = TextQuery(words: words, matchesCase: matchesCase, isPattern: isPattern)
            try await wait { !search.isLooking }
        }

        func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(10)
            while !isDone() {
                try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
                try await Task.sleep(for: .milliseconds(5))
            }
        }
    }

    // MARK: Finding

    @Test("New words take the person to the first place after the caret, and from there on around the text")
    func finds() async throws {
        let bench = try await Bench()
        bench.surface.selection = NSRange(location: 6, length: 0)
        try await bench.look(for: "aa")
        #expect(bench.search.places.count == 3 && bench.search.current == 1)
        #expect(bench.place == "let aa = 1\nlet bb = aa")
        #expect(bench.surface.marked == bench.search.places && bench.surface.current == bench.surface.selection)

        bench.search.next()
        #expect(bench.search.current == 2)
        bench.search.next()
        #expect(bench.search.current == 0 && bench.place == "let aa")
        bench.search.previous()
        #expect(bench.search.current == 2)

        // From wherever the person went meanwhile.
        bench.surface.selection = NSRange(location: 12, length: 0)
        bench.search.next()
        #expect(bench.search.current == 1)
        bench.surface.selection = NSRange(location: 12, length: 0)
        bench.search.previous()
        #expect(bench.search.current == 0)
    }

    @Test("What is marked for other words goes at once, and stays while more of the same are typed")
    func marksAnew() async throws {
        let bench = try await Bench()
        try await bench.look(for: "a")
        let marked = bench.surface.marked
        bench.search.query.words = "aa"
        #expect(!marked.isEmpty && bench.surface.marked == marked)
        try await bench.wait { !bench.search.isLooking }
        bench.search.query.words = "bb"
        #expect(bench.surface.marked.isEmpty && bench.surface.current == nil)
        try await bench.wait { !bench.search.isLooking }
        #expect(bench.surface.marked.count == 2)
    }

    @Test("Words that are nowhere leave the person where they are, and no pattern says so")
    func findsNothing() async throws {
        let bench = try await Bench()
        bench.surface.selection = NSRange(location: 6, length: 0)
        try await bench.look(for: "zz")
        #expect(bench.search.places.isEmpty && bench.search.current == nil && !bench.search.isUnreadable)
        bench.search.next()
        bench.search.previous()
        bench.search.replace()
        await bench.search.replaceAll()
        #expect(bench.surface.selection == NSRange(location: 6, length: 0) && bench.surface.applied.isEmpty)

        try await bench.look(for: "(aa", isPattern: true)
        #expect(bench.search.isUnreadable)
        try await bench.look(for: "(aa)", isPattern: true)
        #expect(!bench.search.isUnreadable && bench.search.places.count == 3)
    }

    @Test("New words take the person to them also when the text changes while they are looked for")
    func findsWhileTyping() async throws {
        let bench = try await Bench()
        bench.search.open()
        bench.search.query.words = "bb"
        bench.document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "// ")
        try await bench.wait { !bench.search.isLooking }
        #expect(bench.search.current == 0 && bench.place == "// let aa = 1\nlet bb")
    }

    @Test("Closing it takes the marks away and gives the keyboard back to the text")
    func closes() async throws {
        let bench = try await Bench()
        try await bench.look(for: "aa")
        bench.search.hasKeyboard = true
        #expect(bench.document.hasKeyboard && !bench.surface.hasKeyboard)
        bench.search.close()
        #expect(!bench.search.isOpen && bench.surface.marked.isEmpty && bench.surface.current == nil)
        #expect(bench.surface.hasKeyboard)

        // The words are there the next time.
        bench.search.open()
        try await bench.wait { bench.search.places.count == 3 }
        #expect(bench.search.query.words == "aa" && bench.search.wantsKeyboard)
    }

    @Test("A place stays on its words while the text changes, and new ones are found")
    func follows() async throws {
        let bench = try await Bench()
        try await bench.look(for: "bb")
        #expect(bench.search.places.count == 2)

        // By others.
        try bench.project.write("// aa bb\n" + Self.text, to: "a.swift")
        try await bench.wait { bench.search.places.count == 3 }
        #expect(bench.surface.marked.map { (bench.shown as NSString).substring(with: $0) } == ["bb", "bb", "bb"])

        // By typing, at once and before anything is looked for again.
        bench.document.storage.replaceCharacters(in: NSRange(location: 0, length: 3), with: "")
        #expect(bench.search.places.map { (bench.shown as NSString).substring(with: $0) } == ["bb", "bb", "bb"])
    }

    // MARK: Replacing

    @Test("One after the other is replaced in its own place, whether the new words are longer or shorter", arguments: ["first", "x", "zz", ""])
    func replaces(replacement: String) async throws {
        let bench = try await Bench()
        try await bench.look(for: "aa")
        bench.search.replacement = replacement
        bench.search.replace()
        #expect(bench.shown == "let \(replacement) = 1\nlet bb = aa\nlet cc = aa + bb\n")
        #expect(bench.search.places.count == 2 && bench.place == "let \(replacement) = 1\nlet bb = aa")

        // At once, and also after everything was looked for again.
        bench.search.replace()
        #expect(bench.shown == "let \(replacement) = 1\nlet bb = \(replacement)\nlet cc = aa + bb\n")
        try await Task.sleep(for: .milliseconds(250))
        #expect(bench.search.current == 0)
        bench.search.replace()
        #expect(bench.shown == "let \(replacement) = 1\nlet bb = \(replacement)\nlet cc = \(replacement) + bb\n")
        #expect(bench.search.places.isEmpty && bench.search.current == nil)

        await bench.document.save()
        #expect(bench.project.text("a.swift") == bench.shown)
    }

    @Test("New words with the old ones in them are not taken for the next place")
    func replacesWithMore() async throws {
        let bench = try await Bench()
        try await bench.look(for: "aa")
        bench.search.replacement = "aab"
        bench.search.replace()
        try await bench.wait { bench.search.places.count == 3 }
        #expect(bench.search.current == 1)
        bench.search.replace()
        #expect(bench.shown == "let aab = 1\nlet bb = aab\nlet cc = aa + bb\n")
    }

    @Test("All of them are replaced in one step, and saved")
    func replacesAll() async throws {
        let bench = try await Bench()
        try await bench.look(for: "let (\\w)\\w", isPattern: true)
        bench.search.replacement = "var $1"
        await bench.search.replaceAll()
        #expect(bench.shown == "var a = 1\nvar b = aa\nvar c = aa + bb\n")
        #expect(bench.surface.applied.count == 1 && bench.search.places.isEmpty)
        try await bench.wait { bench.document.saveState == .saved }
        #expect(bench.project.text("a.swift") == bench.shown)
    }

    @Test("What is typed while all are replaced is not lost")
    func replacesAllWhileTyping() async throws {
        let bench = try await Bench(String(repeating: "aa b\n", count: 40_000))
        try await bench.look(for: "aa")
        bench.search.replacement = "c"
        async let replaced: Void = bench.search.replaceAll()
        await Task.yield()
        bench.document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "typed ")
        await replaced
        #expect(bench.shown == "typed " + String(repeating: "c b\n", count: 40_000))
    }

    @Test("Without a place to be at, the first press only goes to one")
    func goesFirst() async throws {
        let bench = try await Bench()
        try await bench.look(for: "aa")
        bench.surface.selection = NSRange(location: 0, length: 0)
        bench.document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "// ")
        try await bench.wait { bench.search.current == nil }
        bench.search.replacement = "x"
        bench.search.replace()
        #expect(bench.shown == "// " + Self.text && bench.search.current == 0)
        bench.search.replace()
        #expect(bench.shown.hasPrefix("// let x = 1\n"))
    }

    @Test("Nothing is replaced in a file that is only looked at, or that can not be written")
    func looksOnly() async throws {
        let preview = try await Bench(isPreview: true)
        try await preview.look(for: "aa")
        #expect(preview.search.places.count == 3 && !preview.search.canReplace)
        preview.search.replace()
        await preview.search.replaceAll()
        #expect(preview.shown == Self.text && preview.surface.applied.isEmpty)

        let locked = try ProjectFolder(["a.swift": Self.text])
        try locked.setPermissions(0o444, of: "a.swift")
        let document = EditorDocument(url: locked.url("a.swift"), folder: locked.root, files: EditorFileStore())
        await document.open()
        #expect(!document.search.canReplace)
    }
}
