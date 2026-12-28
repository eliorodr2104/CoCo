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
