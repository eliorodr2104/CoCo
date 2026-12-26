#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Terminals of the open chat")
struct ShellModelTerminalTests {

    private let registry = TerminalRegistry(engine: StubTerminalEngine())
    private let folder   = FileManager.default.temporaryDirectory.appending(path: "coco-shell-terminal-\(UUID().uuidString)")

    private func launch() -> ShellModel {
        ShellModel(
            services: AppServices(
                permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
                profileStore     : ProviderProfileStore(fileURL: nil),
                mcpStore         : MCPServerStore(fileURL: nil),
                preferencesStore : PreferencesStore(fileURL: nil),
                shortcutStore    : ShortcutBindingsStore(fileURL: nil),
                conversationStore: DurableConversationStore(storageURL: nil),
                usageLedger      : UsageLedger(fileURL: nil),
                importedUsage    : UsageLedger(fileURL: nil),
                attachmentStore  : AttachmentStore(folder: folder),
                cliProxy         : CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil)),
                terminals        : registry,
                stateURL         : nil
            )
        )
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
        let project = model.sidebar.addProject(from: FileManager.default.temporaryDirectory)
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
}
#endif
