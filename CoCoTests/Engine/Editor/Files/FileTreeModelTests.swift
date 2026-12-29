import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("File tree")
struct FileTreeModelTests {

    private func project() throws -> ProjectFolder {
        try ProjectFolder([
            "README.md": "",
            "Sources/App/Main.swift": "",
            "Sources/App/Main 10.swift": "",
            "Sources/App/Main 2.swift": "",
            "Sources/Übung.swift": "",
            "Tests/MainTests.swift": "",
            ".gitignore": "",
            ".git/HEAD": "",
            ".build/debug/out.o": "",
            "DerivedData/x/y.txt": "",
            "node_modules/left-pad/index.js": "",
            ".DS_Store": "",
        ])
    }

    private func names(_ tree: FileTreeModel) -> [String] {
        tree.rows.map { String(repeating: "  ", count: $0.depth) + $0.node.name }
    }

    private func node(_ name: String, in tree: FileTreeModel) throws -> FileTreeNode {
        try #require(tree.rows.first { $0.node.name == name }).node
    }

    private func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !isDone() {
            try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test("Folders come first, names are in the Finder's order, and what tools make is left out until it is asked for")
    func listsTheProject() async throws {
        let project = try project()
        let tree    = FileTreeModel(folder: project.root)
        #expect(tree.phase == .reading)
        await tree.load()

        #expect(tree.phase == .ready)
        #expect(names(tree) == ["Sources", "Tests", "README.md"])

        tree.showsHidden = true
        #expect(Set(names(tree)) == [
            ".build", ".git", "DerivedData", "node_modules", "Sources", "Tests", ".DS_Store", ".gitignore", "README.md",
        ])
        tree.showsHidden = false
        #expect(names(tree) == ["Sources", "Tests", "README.md"])
    }

    @Test("A folder is read when it is opened, and not before")
    func opensFolders() async throws {
        let project = try project()
        let tree    = FileTreeModel(folder: project.root)
        await tree.load()

        tree.toggle(try node("Sources", in: tree))
        try await wait { tree.rows.count == 5 }
        #expect(names(tree) == ["Sources", "  App", "  Übung.swift", "Tests", "README.md"])
        // The line of a folder goes on for as long as something of it comes.
        #expect(tree.rows.map(\.trunks) == [[], [true], [false], [], []])

        tree.toggle(try node("App", in: tree))
        try await wait { tree.rows.count == 8 }
        #expect(names(tree) == [
            "Sources", "  App", "    Main 2.swift", "    Main 10.swift", "    Main.swift", "  Übung.swift", "Tests", "README.md",
        ])
        #expect(tree.rows[2 ... 5].map(\.trunks) == [[true, true], [true, true], [true, false], [false]])

        // Closed and opened, it is as it was at once.
        tree.toggle(try node("Sources", in: tree))
        #expect(names(tree) == ["Sources", "Tests", "README.md"])
        tree.toggle(try node("Sources", in: tree))
        #expect(tree.rows.count == 8)
    }

    @Test("Files that come and go do so in the folders that are open")
    func followsTheDisk() async throws {
        let project = try project()
        let tree    = FileTreeModel(folder: project.root)
        await tree.load()
        tree.toggle(try node("Tests", in: tree))
        try await wait { tree.rows.count == 4 }

        try project.write("", to: "Tests/More.swift")
        try project.write("", to: "LICENSE")
        try await wait { tree.rows.count == 6 }
        #expect(names(tree) == ["Sources", "Tests", "  MainTests.swift", "  More.swift", "LICENSE", "README.md"])

        try project.remove("Tests")
        try await wait { tree.rows.count == 3 && tree.expanded.isEmpty }
        #expect(names(tree) == ["Sources", "LICENSE", "README.md"])
    }

    @Test("A project without its folder says so, and is there again once the folder is")
    func tellsAMissingFolder() async throws {
        let project = try project()
        let folder  = project.root.appending(path: "Later")
        let tree    = FileTreeModel(folder: folder)
        await tree.load()
        #expect(tree.phase == .missing)
        #expect(tree.rows.isEmpty)

        try project.write("", to: "Later/a.txt")
        await tree.load()
        #expect(tree.phase == .ready)
        #expect(names(tree) == ["a.txt"])
    }

    @Test("A folder that is a link out of the project can not be opened, one that stays in it can")
    func keepsLinksInside() async throws {
        let project = try project()
        try project.link("Away", to: project.outside)
        try project.link("Near", to: project.url("Tests"))
        let tree = FileTreeModel(folder: project.root)
        await tree.load()

        #expect(try !node("Away", in: tree).isFolder)
        #expect(try node("Near", in: tree).isFolder)
        tree.toggle(try node("Near", in: tree))
        try await wait { tree.rows.contains { $0.node.name == "MainTests.swift" } }
        #expect(await FileTreeReader.children(of: project.outside.path, in: tree.root) == nil)
    }

    @Test("A file is found by a part of its name or of its path, the closest first")
    func searches() async throws {
        let project = try project()
        let tree    = FileTreeModel(folder: project.root)
        await tree.load()

        tree.query = "main"
        try await wait { tree.results?.count == 4 }
        #expect(tree.results?.map(\.node.name) == ["Main.swift", "Main 2.swift", "Main 10.swift", "MainTests.swift"])
        #expect(tree.results?.first?.folder == "Sources/App")

        tree.query = "ubung"
        try await wait { tree.results?.map(\.node.name) == ["Übung.swift"] }
        tree.query = "app/main."
        try await wait { tree.results?.map(\.node.name) == ["Main.swift"] }

        // Nothing of what is left out, until it is not.
        tree.query = "index"
        try await wait { tree.results == [] }
        tree.showsHidden = true
        try await wait { tree.results?.map(\.node.name) == ["index.js"] }

        tree.query = ""
        #expect(tree.results == nil)
    }

    @Test("Going to a file opens the folders it is in, also when it is asked before they are read")
    func reveals() async throws {
        let project = try project()
        let tree    = FileTreeModel(folder: project.root)
        let root    = try #require(RealPath.of(project.root.path))
        await tree.reveal(root + "/Sources/App/Main.swift")
        #expect(tree.rows.isEmpty)
        await tree.load()

        #expect(tree.rows.contains { $0.node.name == "Main.swift" })
        #expect(tree.revealed == root + "/Sources/App/Main.swift")
        tree.finishReveal()
        await tree.reveal("/somewhere/else.swift")
        #expect(tree.revealed == nil)
    }
}
