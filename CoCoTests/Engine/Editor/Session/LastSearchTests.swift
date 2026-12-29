#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// What a project was searched for last, in defaults that are never on disk.
@MainActor
@Suite("Last search", .timeLimit(.minutes(1)))
final class LastSearchTests {

    /// Counts how often it is read and written, and keeps it all to itself: a suite that is removed leaves its file behind.
    private final class Defaults: UserDefaults {

        var reads  = 0
        var writes = 0

        private var values: [String: Any] = [:]

        override func data(forKey defaultName: String) -> Data? {
            reads += 1
            return values[defaultName] as? Data
        }

        override func set(_ value: Any?, forKey defaultName: String) {
            writes += 1
            values[defaultName] = value
        }
    }

    private let defaults: Defaults

    init() throws { defaults = try #require(Defaults(suiteName: "coco-last-search-\(UUID().uuidString)")) }

    /// As the app has it at each launch.
    private func launch() -> EditorWorkspace {
        let workspace = EditorWorkspace(files: EditorFileStore())
        workspace.defaults = defaults
        return workspace
    }

    private func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !isDone() {
            try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test("It is there in the project's other files and at the next launch, and in no other project")
    func isKept() async throws {
        let first     = try ProjectFolder(["a.txt": "one two", "b.txt": "two one"])
        let second    = try ProjectFolder(["c.txt": "one"])
        let query     = TextQuery(words: "t.o", matchesCase: true, isPattern: true)
        let workspace = launch()
        workspace.show(first.root)
        let session   = try #require(workspace.session)
        session.open(first.url("a.txt"))
        let search    = try #require(session.active?.search)
        search.open()
        #expect(search.query == TextQuery())
        search.query = query

        session.open(first.url("b.txt"))
        let other = try #require(session.active?.search)
        #expect(other !== search)
        other.open()
        #expect(other.query == query)
        // Also where it is only looked at.
        workspace.look(at: first.url("a.txt"), line: nil, in: first.root)
        workspace.preview?.search.open()
        #expect(workspace.preview?.search.query == query)
        await workspace.save()

        let next = launch()
        next.show(second.root)
        next.session?.open(second.url("c.txt"))
        next.session?.active?.search.open()
        #expect(next.session?.active?.search.query == TextQuery())
        next.show(first.root)
        next.session?.open(first.url("a.txt"))
        next.session?.active?.search.open()
        #expect(next.session?.active?.search.query == query)
    }

    @Test("It is read once, and written once for all that is typed without a pause")
    func isReadOnce() async throws {
        let folder = URL(filePath: "/Nowhere/Project", directoryHint: .isDirectory)
        let search = EditorSearch()
        search.last = LastSearch(folder: folder, defaults: defaults)
        for length in 1...6 {
            search.open()
            search.query.words = String("needle".prefix(length))
            search.close()
            search.open()
        }
        // To close it writes at once.
        #expect(defaults.reads == 1 && defaults.writes == 6)

        for words in ["o", "ot", "oth", "othe", "other"] { search.query.words = words }
        #expect(defaults.writes == 6)
        try await wait { defaults.writes == 7 }

        // And as the keyboard goes elsewhere.
        search.isInWords = true
        search.query.words = "another"
        search.isInWords = false
        #expect(defaults.writes == 8 && defaults.reads == 1)

        let same = URL(filePath: "/Nowhere/Project", directoryHint: .notDirectory)
        #expect(LastSearch(folder: same, defaults: defaults).query.words == "another")
    }

    @Test("Without defaults it is known until the app quits, and what can not be read is nothing")
    func isForgotten() {
        let folder = URL(filePath: "/Nowhere/Project")
        let last   = LastSearch(folder: folder)
        last.note(TextQuery(words: "a"))
        last.save()
        #expect(last.query.words == "a" && LastSearch(folder: folder).query == TextQuery())

        defaults.set(Data("no query".utf8), forKey: "editor.lastSearch:/Nowhere/Project")
        #expect(LastSearch(folder: folder, defaults: defaults).query == TextQuery())
    }
}
#endif
