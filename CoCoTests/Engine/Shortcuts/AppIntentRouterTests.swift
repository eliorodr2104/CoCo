#if os(macOS)
import AppIntents
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("App intents")
struct AppIntentRouterTests {

    private let model = ShellBench.makeModel(terminals: TerminalRegistry(engine: StubTerminalEngine()))

    /// A window that is there, or with no `patience`, one that never comes.
    private func router(patience: Duration = .zero) -> AppIntentRouter {
        AppIntentRouter(shell: model, patience: patience)
    }

    @Test("New Chat leaves the open chat for a new one")
    func newChat() async throws {
        var opened = 0
        model.openMainWindow = { opened += 1 }
        await model.restore()
        model.sidebar.selectThread(model.conversation.conversationID)

        try await router().newChat()

        #expect(model.sidebar.selectedThreadID == nil)
        #expect(opened == 1)
    }

    @Test("Modes, Details and the file search go the window's way, with or without a window")
    func workspace() async throws {
        let router = router()

        try await router.show(.files)
        #expect(model.editor.mode == .files)
        try await router.show(.chat)
        #expect(model.editor.mode == .chat)

        try await router.toggleDetails()
        #expect(model.showsDetails)
        try await router.toggleDetails()
        #expect(!model.showsDetails)

        let requests = model.sidebar.searchFocusRequest
        try await router.searchFiles()
        #expect(model.editor.mode == .files)
        #expect(model.sidebar.searchFocusRequest == requests + 1)
    }

    @Test("During onboarding the workspace is left alone, and Settings still open")
    func onboarding() async {
        model.onboarding.isCompleted = false
        var opened = false
        model.openSettingsWindow = { opened = true }

        await #expect(throws: AppIntentSetupError.self) { try await router().show(.files) }
        await router().openSettings(.providers)

        #expect(model.editor.mode == .chat)
        #expect(model.services.requestedSettingsTab == .providers)
        #expect(opened)
    }

    @Test("A window that comes late, as after a launch, is waited for")
    func lateWindow() async throws {
        var opened = false
        _ = Task {
            try await Task.sleep(for: .milliseconds(150))
            model.openMainWindow = { opened = true }
        }

        try await router(patience: .seconds(5)).toggleDetails()

        #expect(opened)
        #expect(model.showsDetails)
    }

    @Test("Shortcuts names every mode and Settings pane as CoCo does")
    func names() throws {
        for mode in WorkspaceMode.allCases {
            let shown = try #require(WorkspaceMode.caseDisplayRepresentations[mode])
            #expect(String(localized: shown.title) == mode.title)
        }
        for tab in SettingsTab.allCases {
            let shown = try #require(SettingsTab.caseDisplayRepresentations[tab])
            #expect(String(localized: shown.title) == tab.title)
        }
    }
}
#endif
