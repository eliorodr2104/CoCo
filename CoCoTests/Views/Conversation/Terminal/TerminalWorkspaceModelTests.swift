#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Where the terminals of a chat are seen")
struct TerminalWorkspaceModelTests {

    private let folder   = FileManager.default.temporaryDirectory
    private let registry = TerminalRegistry(engine: StubTerminalEngine(), maxExitedSessions: 1)
    private let model    : TerminalWorkspaceModel
    private let scope    : TerminalScope

    init() {
        model = TerminalWorkspaceModel(registry: registry)
        scope = TerminalScope(threadID: UUID(), workspaceURL: folder)
    }

    private func run(_ command: String = "npm test", in scope: TerminalScope? = nil) async throws -> StubTerminalSession {
        let scope = scope ?? self.scope
        await model.runCommand(TerminalCommandSuggestion(label: "Run", command: command), scope: scope, cwd: folder)
        return try #require(model.cardSession(in: scope) as? StubTerminalSession)
    }

    private func background(in scope: TerminalScope? = nil) -> [UUID] {
        model.backgroundSessions(in: scope ?? self.scope).map(\.id)
    }

    private func docked(in scope: TerminalScope? = nil) -> [UUID] {
        model.dockedSessions(in: scope ?? self.scope).map(\.id)
    }

    @Test("Run opens the card and runs the command at once, in the project's folder")
    func runs() async throws {
        let session = try await run("npm test\nnpm run lint")
        #expect(session.commands == ["npm test\nnpm run lint⏎"])
        #expect(session.title == "npm test")
        #expect(session.cwd == folder)
        #expect(model.card(in: scope) == .session(session.id))
        #expect(model.takeFocusRequest(for: session.id))
        #expect(!model.takeFocusRequest(for: session.id))
        #expect(background().isEmpty && docked().isEmpty)
    }

    @Test("Without its folder a command starts nothing, and the card says why")
    func missingFolder() async {
        let gone = folder.appending(path: "gone-\(UUID().uuidString)")
        for cwd in [nil, gone] {
            await model.runCommand(TerminalCommandSuggestion(label: "Run", command: "rm -rf build"), scope: scope, cwd: cwd)
            #expect(model.card(in: scope) == .missingFolder(command: "rm -rf build", folder: cwd))
        }
        #expect(await registry.allSessions().isEmpty)
        model.hideCard(in: scope)
        #expect(model.card(in: scope) == nil)
    }

    @Test("A terminal put away is told of once, and a card without one is not")
    func tellsOfHiding() async throws {
        var hidden = 0
        model.onHide = { hidden += 1 }
        model.noteMissingFolder(in: scope)
        model.hideCard(in: scope)
        #expect(hidden == 0)
        _ = try await run()
        model.hideCard(in: scope)
        model.hideCard(in: scope)
        #expect(hidden == 1)
    }

    @Test("A card put away leaves its shell running, and it comes back as it was")
    func hidesAndReopens() async throws {
        let session = try await run()
        model.hideCard(in: scope)
        #expect(model.card(in: scope) == nil)
        #expect(background() == [session.id])
        #expect(session.isAlive)

        model.reopenBackgroundSession(session.id)
        #expect(model.cardSession(in: scope) === session)
        #expect(background().isEmpty)
        #expect(session.commands == ["npm test⏎"])
        #expect(await registry.allSessions().count == 1)
    }

    @Test("Another command takes the card, and the one before goes on in the background")
    func replaces() async throws {
        let first  = try await run("one")
        let second = try await run("two")
        #expect(model.cardSession(in: scope) === second)
        #expect(background() == [first.id])
        #expect(first.isAlive)
    }

    @Test("One that ended goes with the card, and leaves the background by itself")
    func forgetsEnded() async throws {
        let shown = try await run()
        shown.exit(at: .now)
        #expect(model.cardSession(in: scope) === shown)
        model.hideCard(in: scope)
        #expect(model.session(shown.id) == nil)

        let hidden = try await run()
        model.hideCard(in: scope)
        hidden.exit(at: .now)
        #expect(background().isEmpty)
    }

    @Test("Docking takes it from the card to Details without ending it")
    func docks() async throws {
        let first  = try await run("one")
        let second = try await run("two")
        model.dockCardSession(second.id)
        #expect(model.card(in: scope) == nil)
        #expect(docked() == [second.id])
        #expect(model.selectedTerminalID(in: scope) == second.id)

        model.dockCardSession(first.id)
        #expect(docked() == [second.id, first.id])
        #expect(background().isEmpty)
        #expect(first.isAlive && second.isAlive)

        // Docked already: it is shown there, and not on the card.
        model.reopenBackgroundSession(second.id)
        #expect(model.selectedTerminalID(in: scope) == second.id)
        #expect(model.card(in: scope) == nil)

        model.selectTerminal(nil, in: scope)
        #expect(model.selectedTerminalID(in: scope) == nil)
        model.selectTerminal(first.id, in: scope)
        #expect(model.selectedTerminalID(in: scope) == first.id)
        model.selectTerminal(UUID(), in: scope)
        #expect(model.selectedTerminalID(in: scope) == nil)

        // One that ended can still be read there.
        second.exit(at: .now)
        model.hideCard(in: scope)
        #expect(docked() == [second.id, first.id])
    }

    @Test("A new terminal starts in Details, with nothing typed")
    func opensNew() async throws {
        let session = try #require(await model.openNewTerminal(scope: scope, cwd: folder) as? StubTerminalSession)
        #expect(session.isAlive && session.commands.isEmpty)
        #expect(docked() == [session.id])
        #expect(model.selectedTerminalID(in: scope) == session.id)
        #expect(model.card(in: scope) == nil)
    }

    @Test("Each chat has its own")
    func isolates() async throws {
        let chat   = TerminalScope(threadID: UUID(), workspaceURL: folder)
        let mine   = try await run("mine")
        let theirs = try await run("theirs", in: chat)
        model.dockCardSession(theirs.id)
        #expect(model.cardSession(in: scope) === mine)
        #expect(model.card(in: chat) == nil && docked(in: chat) == [theirs.id])
        #expect(docked().isEmpty && background().isEmpty)
        #expect(model.runningSessions(of: scope.threadID).map(\.id) == [mine.id])
        #expect(Set(model.runningSessions().map(\.id)) == [mine.id, theirs.id])
    }

    @Test("A chat whose project gets another folder keeps its terminals in reach, and they say where they began")
    func followsTheChat() async throws {
        let moved  = TerminalScope(threadID: scope.threadID, workspaceURL: URL(filePath: "/tmp/other"))
        let card   = try await run("card")
        let hidden = try await run("hidden")
        let dock   = await model.openNewTerminal(scope: scope, cwd: folder)
        model.hideCard(in: scope)
        model.reopenBackgroundSession(card.id)

        #expect(model.cardSession(in: moved) === card)
        #expect(background(in: moved) == [hidden.id])
        #expect(docked(in: moved) == [dock.id] && model.selectedTerminalID(in: moved) == dock.id)
        #expect(hidden.origin(apartFrom: moved) == folder && hidden.origin(apartFrom: scope) == nil)

        // What starts from now on is in the new folder, beside them.
        let new = await model.openNewTerminal(scope: moved, cwd: folder)
        #expect(docked(in: moved) == [dock.id, new.id])
        #expect(new.origin(apartFrom: moved) == nil)

        model.reopenBackgroundSession(hidden.id)
        #expect(model.cardSession(in: moved) === hidden)
        await model.terminateSession(hidden.id)
        #expect(hidden.terminations == 1 && model.card(in: moved) == nil)
        await model.cleanup(threadID: moved.threadID)
        #expect(model.runningSessions().isEmpty)
    }

    @Test("A docked terminal is out of sight only while Details are closed, and only as long as it runs")
    func hidesWithDetails() async throws {
        let dock = try #require(await model.openNewTerminal(scope: scope, cwd: folder) as? StubTerminalSession)
        let card = try await run()
        #expect(background().isEmpty)
        #expect(model.backgroundSessions(in: scope, showsDetails: false).map(\.id) == [dock.id])
        #expect(model.isDocked(dock.id) && !model.isDocked(card.id))

        model.selectTerminal(nil, in: scope)
        #expect(model.takeFocusRequest(for: card.id))
        model.reopenBackgroundSession(dock.id)
        #expect(model.selectedTerminalID(in: scope) == dock.id && model.awaitsFocus == dock.id)

        dock.exit(at: .now)
        #expect(model.backgroundSessions(in: scope, showsDetails: false).isEmpty)
        #expect(model.runningSessions().map(\.id) == [card.id])
    }

    @Test("Ending one takes it from everywhere", arguments: ["card", "docked", "background"])
    func terminates(place: String) async throws {
        let other = await model.openNewTerminal(scope: scope, cwd: folder)
        let session = try await run()
        if place == "docked" { model.dockCardSession(session.id) }
        if place == "background" { model.hideCard(in: scope) }

        await model.terminateSession(session.id)
        #expect(session.terminations == 1)
        #expect(model.session(session.id) == nil && model.card(in: scope) == nil && background().isEmpty)
        #expect(docked() == [other.id])
        #expect(model.selectedTerminalID(in: scope) == other.id)
        #expect(await registry.allSessions().map(\.id) == [other.id])
    }

    @Test("A deleted chat's terminals end, in all its folders and also when still being made, and no other's")
    func cleansUp() async throws {
        let elsewhere = TerminalScope(threadID: scope.threadID, workspaceURL: URL(filePath: "/tmp/other"))
        let chat      = TerminalScope(threadID: UUID(), workspaceURL: folder)
        let ended     = [try await run(), try await run(in: elsewhere)]
        let kept      = try await run(in: chat)
        await model.cleanup(threadID: scope.threadID)
        #expect(ended.map(\.terminations) == [1, 1])
        #expect(kept.isAlive && model.cardSession(in: chat) === kept)

        await model.runCommand(TerminalCommandSuggestion(label: "Run", command: "late"), scope: scope, cwd: folder)
        #expect(model.card(in: scope) == nil)
        #expect(await registry.allSessions().map(\.id) == [kept.id])
    }

    @Test("What the registry lets go of to make room is not shown empty")
    func followsRegistry() async throws {
        var old: [StubTerminalSession] = []
        for index in 0 ..< 2 {
            let session = try #require(await model.openNewTerminal(scope: scope, cwd: folder) as? StubTerminalSession)
            old.append(session)
            session.exit(at: Date(timeIntervalSince1970: Double(index)))
        }
        let new = await model.openNewTerminal(scope: scope, cwd: folder)
        #expect(docked() == [old[1].id, new.id])
    }

    @Test("Quitting ends all of them, and a restart that is called off leaves room for more")
    func shutsDown() async throws {
        let first = try await run()
        await model.shutdownAll()
        #expect(first.terminations == 1)
        #expect(model.card(in: scope) == nil)
        #expect(try await run().isAlive)
    }
}

private extension StubTerminalSession {

    var isAlive: Bool { terminations == 0 && !hasExited }
}
#endif
