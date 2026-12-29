import AppKit
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Editor session")
struct EditorSessionTests {

    private func session(_ project: ProjectFolder) -> EditorSession {
        EditorSession(folder: project.root, files: EditorFileStore())
    }

    private func wait(sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !isDone() {
            try #require(ContinuousClock.now < deadline, "Nothing came of it", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test("A file has one tab, whatever name it is opened by, and a new one opens beside the one that is shown")
    func opensOnce() async throws {
        let project = try ProjectFolder(["a.txt": "a", "b.txt": "b", "c.txt": "c"])
        try project.link("also a.txt", to: project.url("a.txt"))
        let session = session(project)

        session.open(project.url("a.txt"))
        session.open(project.url("b.txt"))
        try await wait { session.tabs.allSatisfy { $0.phase == .open } }
        #expect(session.tabs.map(\.name) == ["a.txt", "b.txt"])
        #expect(session.active?.name == "b.txt")

        session.open(project.url("a.txt"), line: 3)
        #expect(session.tabs.count == 2)
        #expect(session.active?.name == "a.txt")

        session.open(project.url("c.txt"))
        #expect(session.tabs.map(\.name) == ["a.txt", "c.txt", "b.txt"])

        session.open(project.url("also a.txt"))
        try await wait { session.tabs.count == 3 }
        #expect(session.active?.name == "a.txt")
    }

    @Test("A glance takes the tab of the one before, and a file that is open keeps the tab it has")
    func glances() async throws {
        let project = try ProjectFolder(["a.txt": "a", "b.txt": "b", "c.txt": "c", "d.txt": "d"])
        try project.link("also a.txt", to: project.url("a.txt"))
        let session = session(project)
        func names() -> [String] { session.tabs.map(\.name) }

        for name in ["a.txt", "b.txt"] { session.open(project.url(name)) }
        session.choose(session.tabs[0].id)
        session.open(project.url("c.txt"), isTransient: true)
        #expect(names() == ["a.txt", "c.txt", "b.txt"] && session.transientID == session.activeID)

        let slot = session.tabs[1].slot
        session.open(project.url("d.txt"), isTransient: true)
        #expect(names() == ["a.txt", "d.txt", "b.txt"] && session.active?.name == "d.txt" && session.active?.slot == slot)

        // Beside the tab that is shown, where it is to stay if there is a second click.
        session.choose(session.tabs[2].id)
        session.open(project.url("c.txt"), isTransient: true)
        #expect(names() == ["a.txt", "b.txt", "c.txt"] && session.active?.name == "c.txt" && session.active?.slot != slot)
        try await wait { session.tabs.allSatisfy { $0.phase == .open } }

        session.open(project.url("b.txt"), isTransient: true)
        #expect(names() == ["a.txt", "b.txt", "c.txt"] && session.active?.name == "b.txt")
        #expect(session.transientID == session.tabs[2].id)

        // By another name of one that is open, the slot is given up for that one.
        session.open(project.url("also a.txt"), isTransient: true)
        try await wait { names() == ["a.txt", "b.txt"] }
        #expect(session.active?.name == "a.txt" && session.transientID == nil)
    }

    @Test("A second click has the tab stay, and the next glance has one of its own")
    func keeps() async throws {
        let project = try ProjectFolder(["a.txt": "a", "b.txt": "b", "c.txt": "c"])
        let session = session(project)
        session.open(project.url("a.txt"), isTransient: true)
        let first = try #require(session.active)
        session.open(project.url("a.txt"))
        #expect(session.active === first && session.transientID == nil)

        session.open(project.url("b.txt"), isTransient: true)
        session.open(project.url("c.txt"))
        #expect(session.tabs.map(\.name) == ["a.txt", "b.txt", "c.txt"])
        #expect(session.transientID == session.tabs[1].id)
        await session.close(session.tabs[1].id)
        #expect(session.tabs.map(\.name) == ["a.txt", "c.txt"] && session.transientID == nil)
    }

    @Test("Two clicks give a file a tab of its own beside the glance before it, which the next glance takes")
    func separates() throws {
        let project = try ProjectFolder(["a.txt": "a", "b.txt": "b", "c.txt": "c"])
        let session = session(project)
        func names() -> [String] { session.tabs.map(\.name) }
        func clickTwice(_ name: String) {
            session.open(project.url(name), isTransient: true)
            session.separateGlance(at: project.url(name))
            session.open(project.url(name))
        }

        session.open(project.url("a.txt"), isTransient: true)
        let first = try #require(session.active)
        let slot  = first.slot
        clickTwice("b.txt")
        #expect(names() == ["a.txt", "b.txt"] && session.active?.name == "b.txt")
        #expect(session.tabs[0] === first && first.slot == slot && session.transientID == first.id)

        session.open(project.url("c.txt"), isTransient: true)
        #expect(names() == ["b.txt", "c.txt"] && session.transientID == session.activeID)

        // One that was glanced at before stays where it is, and nothing that was long gone comes back.
        clickTwice("c.txt")
        #expect(names() == ["b.txt", "c.txt"] && session.transientID == nil)
        session.open(project.url("a.txt"), isTransient: true)
        #expect(names() == ["b.txt", "c.txt", "a.txt"] && session.transientID == session.activeID)
    }

    @Test("The first of two clicks puts a file where the second leaves it: beside the tab that was shown", arguments: [
        // The glance before is on the right of the tab that is shown, right beside it, on the left of it, and it.
        (["a", "b", "glance"], "a"), (["a", "glance", "b"], "a"), (["glance", "a", "b"], "b"), (["a", "glance", "b"], "glance"),
    ])
    func staysPut(tabs: [String], shown: String) throws {
        let project = try ProjectFolder(["a": "", "b": "", "glance": "", "new": ""])
        let session = session(project)
        func names() -> [String] { session.tabs.map(\.name) }
        for name in tabs { session.open(project.url(name), isTransient: name == "glance") }
        try #require(names() == tabs)
        session.choose(try #require(session.tabs.first { $0.name == shown }).id)
        let glance   = try #require(session.tabs.first { $0.name == "glance" })
        let expected = tabs.flatMap { $0 == shown ? [$0, "new"] : [$0] }

        session.open(project.url("new"), isTransient: true)
        let new = try #require(session.active)
        #expect(names() == expected.filter { $0 != "glance" })
        session.separateGlance(at: project.url("new"))
        session.open(project.url("new"))
        #expect(names() == expected && session.active === new)
        #expect(session.transientID == glance.id && Set(session.tabs.map(\.slot)).count == 4)

        // One that is open is only shown.
        session.open(project.url("a"), isTransient: true)
        session.separateGlance(at: project.url("a"))
        session.open(project.url("a"))
        #expect(names() == expected && session.active?.name == "a" && session.transientID == glance.id)
    }

    @Test("A file that is glanced at can be typed in, and stays once it is; what an agent writes does not have it stay")
    func staysOnceTypedIn() async throws {
        let project = try ProjectFolder(["a.txt": "a\n", "b.txt": "b\n"])
        let session = session(project)
        session.open(project.url("a.txt"), isTransient: true)
        let document = try #require(session.active)
        try await wait { document.phase == .open }
        #expect(!document.isPreview && document.isWritable && session.transientID == document.id)

        try project.write("theirs\n", to: "a.txt")
        try await wait { document.storage.string == "theirs\n" }
        #expect(session.transientID == document.id)

        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "mine ")
        #expect(session.transientID == nil)
        session.open(project.url("b.txt"), isTransient: true)
        #expect(session.tabs.map(\.name) == ["a.txt", "b.txt"])
        await session.save()
        #expect(project.text("a.txt") == "mine theirs\n")
    }

    @Test("A file that could not be read is tried again when it is asked for again")
    func triesAgain() async throws {
        let project = try ProjectFolder()
        let session = session(project)
        await session.tree.load()
        session.open(project.url("a.txt"))
        try await wait { session.active?.phase == .failed(.missing) }

        try project.write("one\ntwo\n", to: "a.txt")
        session.open(project.url("a.txt"))
        try await wait { session.active?.phase == .open }
        #expect(session.tabs.count == 1)
        #expect(session.active?.storage.string == "one\ntwo\n")
        try await wait { session.tree.revealed == session.active?.path }
    }

    @Test("The tree goes to a file that is opened, and to one that can not be shown", arguments: [
        "Sources/App/main.swift", "web/logo.dat",
    ])
    func showsInTree(path: String) async throws {
        let project = try ProjectFolder(["Sources/App/main.swift": "a"])
        try project.write(Data([0, 1, 2]), to: "web/logo.dat")
        let session = session(project)
        await session.tree.load()

        session.open(project.url(path))
        try await wait { session.tree.revealed != nil }
        #expect(session.active?.file?.relativePath == path)
        #expect(session.tree.revealed == session.active?.path)
        #expect(session.tree.rows.contains { $0.node.path == session.active?.path })
    }

    @Test("The row that is opened is the chosen one, also when it is a link out of the project")
    func choosesTheRow() async throws {
        let project = try ProjectFolder()
        try project.link("a.txt", to: project.outside)
        let session = session(project)
        await session.tree.load()
        let row = try #require(session.tree.rows.first).node

        session.open(URL(filePath: row.path))
        #expect(session.active?.path == row.path)
        try await wait { session.active?.phase == .failed(.outsideProject) }
        #expect(session.active?.path == row.path)
    }

    @Test("An agent is at the file it writes and at no other, until that is closed", arguments: [ModelProvider.codex, nil])
    func tellsWhoIsThere(agent: ModelProvider?) async throws {
        let project = try ProjectFolder(["a.txt": "a\n", "b.txt": "b\n"])
        let session = session(project)
        session.activeAgent = { agent }
        for name in ["a.txt", "b.txt"] { session.open(project.url(name)) }
        try await wait { session.tabs.allSatisfy { $0.phase == .open } }
        #expect(session.lights.isEmpty)

        try project.write("A\n", to: "a.txt")
        try await wait { !session.lights.isEmpty }
        let tab = session.tabs[0]
        #expect(session.lights.keys.map(\.self) == [tab.path])
        #expect(session.lights[tab.path] == tab.glow.latest && tab.glow.latest?.provider == agent)
        #expect(AgentDot.words(for: tab.glow.latest) == (agent == nil ? "Another app is editing it" : "Codex is editing it"))

        await session.close(tab.id)
        #expect(session.lights.isEmpty && AgentDot.words(for: nil) == nil)
    }

    @Test("A tab saves what was typed as it is closed, and the one that takes its place is shown")
    func savesOnClose() async throws {
        let project = try ProjectFolder(["a.txt": "a\n", "b.txt": "b\n", "c.txt": "c\n"])
        let session = session(project)
        for name in ["a.txt", "b.txt", "c.txt"] { session.open(project.url(name)) }
        try await wait { session.tabs.allSatisfy { $0.phase == .open } }

        let middle = session.tabs[1]
        session.choose(middle.id)
        middle.storage.replaceCharacters(in: NSRange(location: 0, length: 1), with: "B")
        await session.close(middle.id)

        #expect(project.text("b.txt") == "B\n")
        #expect(session.tabs.map(\.name) == ["a.txt", "c.txt"])
        #expect(session.active?.name == "c.txt")
        #expect(session.leaving == nil)

        await session.close(session.tabs[1].id)
        await session.close(session.tabs[0].id)
        #expect(session.active == nil)
    }

    @Test("A tab that can not be saved stays until the person says what to do")
    func asksBeforeLosing() async throws {
        let project = try ProjectFolder(["a.txt": "one\n"])
        let session = session(project)
        session.open(project.url("a.txt"))
        try await wait { session.active?.phase == .open }
        let document = try #require(session.active)

        document.storage.replaceCharacters(in: NSRange(location: 0, length: 3), with: "mine")
        try project.write("theirs\n", to: "a.txt")
        await session.close(document.id)
        #expect(session.tabs.count == 1)
        #expect(session.leaving === document)
        #expect(session.unsaved.count == 1)
        #expect(project.text("a.txt") == "theirs\n")

        session.leavingID = nil
        await session.close(document.id)
        session.discard(document.id)
        #expect(session.tabs.isEmpty)
        #expect(session.leaving == nil)
        #expect(project.text("a.txt") == "theirs\n")
    }

    @Test("Each project keeps its tabs while another one is on screen, and all are saved at once")
    func keepsProjectsApart() async throws {
        let first     = try ProjectFolder(["a.txt": "a"])
        let second    = try ProjectFolder(["b.txt": "b"])
        let workspace = EditorWorkspace(files: EditorFileStore())
        workspace.show(first.root)
        let session = try #require(workspace.session)
        session.open(first.url("a.txt"))
        workspace.show(second.root)
        #expect(workspace.session?.tabs.isEmpty == true)
        workspace.session?.open(second.url("b.txt"))
        try await wait { session.active?.phase == .open && workspace.session?.active?.phase == .open }

        session.active?.storage.replaceCharacters(in: NSRange(location: 0, length: 1), with: "A")
        workspace.session?.active?.storage.replaceCharacters(in: NSRange(location: 0, length: 1), with: "B")
        #expect(workspace.unsaved.count == 2)
        await workspace.save()
        #expect(workspace.unsaved.isEmpty)
        #expect(first.text("a.txt") == "A")
        #expect(second.text("b.txt") == "B")

        workspace.show(first.root)
        #expect(workspace.session === session)
        workspace.show(nil)
        #expect(workspace.session == nil)
    }
}
