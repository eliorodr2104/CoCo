#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Terminals of the open chat")
struct ShellModelTerminalTests {

    private let registry = TerminalRegistry(engine: StubTerminalEngine())
    private let folder   = FileManager.default.temporaryDirectory

    private func launch() -> ShellModel { ShellBench.makeModel(terminals: registry) }

    /// Links the open chat's project to another folder, as the importer does.
    private func link(_ model: ShellModel, to folder: URL) throws {
        let id    = model.conversation.conversationID
        let index = try #require(model.sidebar.projects.firstIndex { $0.threads.contains { $0.id == id } })
        model.sidebar.projects[index].folderURL = folder
    }

    private func waitUntil(
        sourceLocation: SourceLocation = #_sourceLocation,
        _ isTrue      : () -> Bool
    ) async throws {
        let limit = ContinuousClock.now + .seconds(5)
        while !isTrue() {
            try #require(ContinuousClock.now < limit, "Took too long", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test("Run in the chat goes to its project's folder, and deleting the chat ends what it started")
    func runsAndCleansUp() async throws {
        let model   = launch()
        let project = model.sidebar.addProject(from: folder)
        let id      = model.conversation.conversationID
        // The preview's sample chat, in a project of its own.
        model.sidebar.removeThread(id)
        model.sidebar.draftProjectID = project.id
        model.conversation.onFirstMessage?(id, "Chat")
        model.conversation.onRunTerminalCommand?(TerminalCommandSuggestion(label: "Run", command: "ls"))
        try await waitUntil { model.terminals.cardSession(in: model.terminalScope) != nil }
        let scope   = model.terminalScope
        let session = try #require(model.terminals.cardSession(in: scope) as? StubTerminalSession)
        #expect(scope.threadID == id)
        #expect(session.commands == ["ls⏎"])
        #expect(session.cwd == scope.workspaceURL)

        // Another chat, and it goes on.
        model.startNewThread()
        #expect(model.terminals.card(in: model.terminalScope) == nil)
        #expect(session.terminations == 0)

        model.deleteThread(id)
        try await waitUntil { session.terminations == 1 }
        #expect(model.terminals.card(in: scope) == nil)
    }

    @Test("A project without a folder says so, for a command and for a new terminal")
    func noFolder() async throws {
        let model   = launch()
        let project = SidebarProject(name: "Nowhere", folderURL: nil)
        model.sidebar.adopt(project)
        model.sidebar.removeThread(model.conversation.conversationID)
        model.sidebar.createThread(id: model.conversation.conversationID, in: project.id, title: "Chat")
        let scope = model.terminalScope
        #expect(scope.workspaceURL == nil)
        model.openNewTerminal()
        #expect(model.terminals.card(in: scope) == .missingFolder(command: nil, folder: nil))
        model.runTerminalCommand(TerminalCommandSuggestion(label: "Run", command: "ls"))
        try await waitUntil { model.terminals.card(in: scope) == .missingFolder(command: "ls", folder: nil) }
        #expect(await registry.allSessions().isEmpty)
    }

    @Test("A chat linked to another folder still has the terminals that run: in the badge, to show and to end")
    func staysInReach() async throws {
        let model = launch()
        ShellBench.openChat(in: folder, of: model)
        // It has its place in the sidebar with its first message.
        let id = model.conversation.conversationID
        model.sidebar.createThread(id: id, in: model.sidebar.draftProjectID, title: "Chat")
        model.runTerminalCommand(TerminalCommandSuggestion(label: "Run", command: "ls"))
        try await waitUntil { model.terminals.cardSession(in: model.terminalScope) != nil }
        let began   = model.terminalScope
        let session = try #require(model.terminals.cardSession(in: began) as? StubTerminalSession)
        model.terminals.hideCard(in: began)

        try link(model, to: folder.appending(path: "elsewhere"))
        #expect(model.terminalScope.threadID == id && model.terminalScope.workspaceURL != began.workspaceURL)
        #expect(model.hiddenTerminals.map(\.id) == [session.id])
        #expect(session.origin(apartFrom: model.terminalScope) == began.workspaceURL)
        #expect(model.terminals.runningSessions(of: id).count == 1)

        model.showTerminal(session.id)
        #expect(model.terminals.cardSession(in: model.terminalScope) === session)
        #expect(model.hiddenTerminals.isEmpty && !model.showsDetails)

        await model.terminals.terminateSession(session.id)
        #expect(session.terminations == 1 && model.terminals.runningSessions().isEmpty)
    }

    @Test("Closing Details puts their terminals in the badge, and one that is asked for there opens them again")
    func showsDocked() async throws {
        let model = launch()
        ShellBench.openChat(in: folder, of: model)
        model.showsDetails = true
        model.openNewTerminal()
        try await waitUntil { model.selectedTerminalID != nil }
        let id = try #require(model.selectedTerminalID)
        #expect(model.hiddenTerminals.isEmpty)

        model.selectedTerminalID = nil
        model.showsDetails = false
        #expect(model.hiddenTerminals.map(\.id) == [id])

        model.showTerminal(id)
        #expect(model.showsDetails && model.selectedTerminalID == id)
        #expect(model.terminals.awaitsFocus == id)
        #expect(model.hiddenTerminals.isEmpty)
    }

    @Test("Opened beside a diff Details show its files, and a terminal only when that is what was asked for")
    func opensBesideDiff() async throws {
        let model = launch()
        ShellBench.openChat(in: folder, of: model)
        model.changes.select(.commits)
        model.openNewTerminal()
        try await waitUntil { model.selectedTerminalID != nil }
        let id = try #require(model.selectedTerminalID)

        model.showsDetails = true
        #expect(model.changes.section == .commits && model.selectedTerminalID == id, "Without a diff they are as they were left")
        model.showsDetails = false

        model.diffCard.open { nil }
        model.showsDetails = true
        #expect(model.changes.section == .changes && model.selectedTerminalID == nil)
        model.showsDetails = false

        model.showTerminal(id)
        #expect(model.showsDetails && model.selectedTerminalID == id)
    }

    @Test("A worktree is in use while a terminal runs in it, by where it was started or where its shell is")
    func usesWorktree() async throws {
        let model    = launch()
        let worktree = folder.appending(path: "coco-tree")
        let scope    = TerminalScope(threadID: UUID(), workspaceURL: worktree)
        #expect(!model.isInUse(worktree))

        let session = try #require(await model.terminals.openNewTerminal(scope: scope, cwd: worktree) as? StubTerminalSession)
        #expect(model.isInUse(worktree) && model.isInUse(worktree.deletingLastPathComponent()))
        #expect(!model.isInUse(folder.appending(path: "coco-tree-2")), "Only the name begins the same")
        #expect(!model.isInUse(worktree.appending(path: "Sources")))
        session.cwd = folder
        #expect(model.isInUse(worktree), "It was started there")

        // One of another project, which went there by itself.
        let other   = folder.appending(path: "coco-other")
        let visitor = try #require(
            await model.terminals.openNewTerminal(scope: TerminalScope(threadID: UUID(), workspaceURL: folder), cwd: folder) as? StubTerminalSession
        )
        #expect(!model.isInUse(other))
        visitor.cwd = other.appending(path: "Sources")
        #expect(model.isInUse(other))

        visitor.exit(at: .now)
        session.exit(at: .now)
        #expect(!model.isInUse(other) && !model.isInUse(worktree))
    }

    #if DEBUG
    @Test("The Debug menu opens a real terminal in the open chat, also from the made-up one", arguments: [false, true], [false, true])
    func opensSample(inDetails: Bool, fromSample: Bool) async throws {
        let model = launch()
        ShellBench.openChat(in: folder, of: model)
        model.services.debugPreview.showsShowcase = fromSample
        #expect(model.showsSample == fromSample)

        model.openSampleTerminal(inDetails: inDetails)
        #expect(!model.showsSample)
        try await waitUntil { !model.terminals.runningSessions().isEmpty && model.showsDetails == inDetails }
        let session = try #require(model.terminals.runningSessions().first as? StubTerminalSession)
        #expect(session.scope == model.terminalScope)
        #expect(session.commands == (inDetails ? [] : [ShellModel.sampleCommand.command + "⏎"]))
        #expect(model.terminals.dockedSessions(in: model.terminalScope).count == (inDetails ? 1 : 0))
        #expect((model.terminals.cardSession(in: model.terminalScope) != nil) == !inDetails)
    }
    #endif
}
#endif
