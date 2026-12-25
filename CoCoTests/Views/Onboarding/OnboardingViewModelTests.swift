#if os(macOS)
import CoreGraphics
import Foundation
import Testing
@testable import CoCo

@MainActor
struct OnboardingViewModelTests {

    /// Nothing is persisted (`stateURL` is nil), and keys saved on this Mac are ignored.
    private func makeModel() -> OnboardingViewModel {
        let model = OnboardingViewModel(
            services: AppServices(),
            stateURL: nil
        )
        model.savedAPIKeyProviders = []
        return model
    }

    private func discovery(
        _ provider: ModelProvider,
        status    : ProviderDiscoveryResult.Status = .ready
    ) -> ProviderDiscoveryResult {
        ProviderDiscoveryResult(
            provider    : provider,
            bridge      : .claudeCLI,
            displayName : provider.title,
            executable  : "agent",
            resolvedPath: status == .ready ? "/usr/local/bin/agent" : nil,
            status      : status,
            loginStatus : .authenticated,
            loginHint   : "agent login"
        )
    }

    private func focusPath(
        from start: ModelProvider,
        _ move    : (OnboardingViewModel) -> Void
    ) -> ModelProvider {
        let model = makeModel()
        model.focusedProvider = start
        move(model)
        return model.focusedProvider
    }

    // MARK: - Settings

    @Test("Safe reads turned off in Settings stay off when the onboarding comes back and the theme changes")
    func revokedSafeReadsStayRevoked() async {
        let policy   = ProviderPermissionPolicy(storageURL: nil)
        let services = AppServices(
            permissionPolicy : policy,
            mcpStore         : MCPServerStore(fileURL: nil),
            preferencesStore : PreferencesStore(fileURL: nil),
            shortcutStore    : ShortcutBindingsStore(fileURL: nil),
            conversationStore: DurableConversationStore(storageURL: nil)
        )
        await services.restoration?.value
        let model = OnboardingViewModel(services: services, stateURL: nil)
        model.defaultPermissionMode = .allowSafeReads
        model.applyToServices()
        #expect(services.allowSafeReads)

        // Settings, without the file it writes.
        services.allowSafeReads       = false
        services.activeEditorFontSize = 16
        model.syncFromServices()
        #expect(model.defaultPermissionMode == .askEveryTime)

        model.selectedTheme = CoCoTheme.allCases.first { $0 != model.selectedTheme } ?? model.selectedTheme
        model.applyToServices()
        #expect(!services.allowSafeReads)
        #expect(services.activeTheme == model.selectedTheme)
        #expect(services.activeEditorFontSize == 16)
        // Both changes reach the policy through tasks of their own.
        for _ in 0 ..< 100 where await policy.allowsSafeReadsDefault() { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(await policy.allowsSafeReadsDefault() == false)
    }

    // MARK: - Ready count

    @Test("Ollama and API keys can be set up, and are never told as ready while no chat can use them")
    func directProvidersAreNotReady() {
        let model = makeModel()
        model.handshakeByProvider[.ollama] = .ready(agentName: "2 local models found")
        model.savedAPIKeyProviders         = [.openAIAPI, .openRouter]
        model.handshakeByProvider[.openAIAPI] = .ready(agentName: nil)
        #expect(model.readyCount == 0 && model.completedStageCount == 0)
        #expect([.ollama, .openAIAPI].allSatisfy { model.tileState(for: $0) == .setUp })
        #expect(model.tileState(for: .openRouter) == .keySaved)
        #expect([OnboardingTileState.available, .keySaved, .setUp].allSatisfy { $0.title.localizedStandardContains("not usable in chats yet") })
    }

    @Test("Ready count adds up the CLIs that were found")
    func readyCountCountsCLIs() {
        let model = makeModel()
        model.discoveryByProvider[.codex]  = discovery(.codex)
        model.discoveryByProvider[.claudeCode] = discovery(.claudeCode)
        #expect(model.readyCount == 2 && model.completedStageCount == 1)

        model.handshakeByProvider[.codex] = .needsLogin(message: "Sign in")
        #expect(model.readyCount == 1)
    }

    // MARK: - Keyboard

    @Test("Left and right visit all ten providers in reading order and wrap")
    func horizontalNavigation() {
        let model = makeModel()
        var visited = [model.focusedProvider]
        for _ in 1..<10 {
            model.moveFocus(by: 1)
            visited.append(model.focusedProvider)
        }
        #expect(
            visited == [
                .claudeCode, .codex, .antigravity, .mistral,
                .openCode, .ollama,
                .gemini, .openAIAPI, .anthropic, .openRouter,
            ]
        )

        model.moveFocus(by: 1)
        #expect(model.focusedProvider == .claudeCode)
        model.moveFocus(by: -1)
        #expect(model.focusedProvider == .openRouter)
    }

    @Test(
        "Down moves to the tile below",
        arguments: [
            (ModelProvider.claudeCode, ModelProvider.openCode),
            (.codex, .openCode),
            (.antigravity, .ollama),
            (.mistral, .ollama),
            (.openCode, .gemini),
            (.ollama, .openRouter),
            (.anthropic, .anthropic),
        ]
    )
    func downNavigation(
        start   : ModelProvider,
        expected: ModelProvider
    ) {
        #expect(focusPath(from: start) { $0.moveFocusToRow(below: true) } == expected)
    }

    @Test(
        "Up moves to the nearest tile above",
        arguments: [
            (ModelProvider.openCode, ModelProvider.claudeCode),
            (.ollama, .mistral),
            (.gemini, .openCode),
            (.openAIAPI, .openCode),
            (.anthropic, .ollama),
            (.openRouter, .ollama),
            (.codex, .codex),
        ]
    )
    func upNavigation(
        start   : ModelProvider,
        expected: ModelProvider
    ) {
        #expect(focusPath(from: start) { $0.moveFocusToRow(below: false) } == expected)
    }

    @Test("The pointer moves the focus, and gives it up to the arrow keys until it moves again")
    func pointerAndKeyboardShareFocus() {
        let model = makeModel()
        let still = CGPoint(x: 10, y: 10)
        #expect(model.hover(.codex, pointer: still))
        #expect(model.focusedProvider == .codex)

        model.moveFocus(by: 1)
        model.holdFocus(against: still)
        #expect(!model.hover(.codex, pointer: still))
        #expect(model.focusedProvider == .antigravity)

        #expect(model.hover(.codex, pointer: CGPoint(x: 11, y: 10)))
        #expect(model.focusedProvider == .codex)

        model.selectProvider(.codex)
        #expect(!model.hover(.ollama, pointer: .zero))
        #expect(model.focusedProvider == .codex)
    }

    // MARK: - Primary action

    @Test("A CLI goes from Check Again to Verify to Done, with the folder optional")
    func cliPrimaryAction() {
        let model = makeModel()
        model.discoveryByProvider[.codex] = discovery(.codex, status: .missing)
        #expect(model.primaryAction(for: .codex) == .checkAgain)

        model.discoveryByProvider[.codex] = discovery(.codex)
        #expect(model.stepProgress(for: .codex).completed == 1)
        #expect(model.primaryAction(for: .codex) == .verify)

        model.handshakeByProvider[.codex] = .checking
        #expect(model.primaryAction(for: .codex) == .verifying)
        #expect(!model.isPrimaryActionEnabled(for: .codex))

        model.handshakeByProvider[.codex] = .ready(agentName: nil)
        #expect(model.stepProgress(for: .codex).completed == 2)
        #expect(model.primaryAction(for: .codex) == .done)
    }

    @Test("ACP is offered for an installed CLI that has an adapter, until it is set up on ACP")
    func acpOffer() {
        let model = makeModel()
        model.profiles = ProviderProfile.defaultProfiles
        #expect(model.offeredACPAdapter(for: .codex) == nil)

        model.discoveryByProvider[.codex] = discovery(.codex)
        #expect(model.offeredACPAdapter(for: .codex)?.provider == .codex)

        model.profiles[.codex] = ACPAdapterRecommendation.recommendation(for: .codex)?.makeACPProfile()
        #expect(model.offeredACPAdapter(for: .codex) == nil)

        // Speaks ACP by itself.
        model.discoveryByProvider[.antigravity] = discovery(.antigravity)
        #expect(model.offeredACPAdapter(for: .antigravity) == nil)
    }

    @Test("An API provider goes from Save Key to Verify to Done, and a new key asks to be saved")
    func apiPrimaryAction() {
        let model = makeModel()
        #expect(model.primaryAction(for: .openAIAPI) == .saveKey)
        #expect(!model.isPrimaryActionEnabled(for: .openAIAPI))

        model.apiKeyDrafts[.openAIAPI] = "draft"
        #expect(model.isPrimaryActionEnabled(for: .openAIAPI))

        model.apiKeyDrafts[.openAIAPI] = ""
        model.savedAPIKeyProviders     = [.openAIAPI]
        #expect(model.primaryAction(for: .openAIAPI) == .verify)

        model.verifyConnection(for: .openAIAPI)
        #expect(model.stepProgress(for: .openAIAPI).completed == 3)
        #expect(model.primaryAction(for: .openAIAPI) == .done)

        model.apiKeyDrafts[.openAIAPI] = "replacement"
        #expect(model.primaryAction(for: .openAIAPI) == .saveKey)
    }

    @Test("A verified step does not count while an earlier one is missing")
    func stepsStaySequential() {
        let model = makeModel()
        model.handshakeByProvider[.codex] = .ready(agentName: nil)
        #expect(model.stepProgress(for: .codex).completed == 0)
        #expect(model.primaryAction(for: .codex) == .checkAgain)
    }

    @Test("Ollama verifies once its endpoint is valid, then is done")
    func ollamaPrimaryAction() {
        let model = makeModel()
        #expect(model.primaryAction(for: .ollama) == .verify)
        #expect(model.isPrimaryActionEnabled(for: .ollama))

        model.setEndpoint("not a url", for: .ollama)
        #expect(!model.isPrimaryActionEnabled(for: .ollama))

        model.setEndpoint("http://localhost:11434", for: .ollama)
        model.handshakeByProvider[.ollama] = .ready(agentName: nil)
        #expect(model.primaryAction(for: .ollama) == .done)
    }

    // MARK: - Truthful status

    @Test("Finding a CLI or saving a key never reads as verified")
    func foundIsNotVerified() {
        let model = makeModel()
        #expect(model.tileState(for: .claudeCode) == .pending)

        model.discoveryByProvider[.claudeCode] = discovery(.claudeCode)
        model.savedAPIKeyProviders             = [.anthropic]
        #expect(model.tileState(for: .claudeCode) == .found)
        #expect(model.tileState(for: .anthropic) == .keySaved)
        #expect(model.headlineText == "1 agent found on this Mac · 1 API key saved")

        model.handshakeByProvider[.claudeCode] = .ready(agentName: nil)
        #expect(model.tileState(for: .claudeCode) == .verified)
        #expect(model.headlineText == "1 verified · 1 API key saved")
    }

    @Test("Changing an endpoint discards the verification made against the old one")
    func endpointChangeResetsVerification() {
        let model = makeModel()
        model.savedAPIKeyProviders = [.openAIAPI]
        model.verifyConnection(for: .openAIAPI)
        #expect(model.tileState(for: .openAIAPI) == .setUp)

        model.setEndpoint("https://proxy.example.com/v1", for: .openAIAPI)
        #expect(model.tileState(for: .openAIAPI) == .keySaved)
    }

    @Test("Leaving a screen never strands a provider in checking")
    func leavingStopsChecking() {
        let model = makeModel()
        model.selectProvider(.ollama)
        model.handshakeByProvider[.ollama] = .checking
        model.goBack()
        #expect(model.tileState(for: .ollama) == .available)
    }

    // MARK: - Workspace

    @Test("Only a folder can become the workspace")
    func workspaceMustBeAFolder() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-onboarding-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("note.txt")
        try Data().write(to: file)

        let model = makeModel()
        #expect(!model.selectWorkspace(file))
        #expect(model.selectedWorkspaceURL == nil)
        #expect(model.selectWorkspace(folder))
        #expect(model.selectedWorkspaceURL == folder)
    }

    @Test("Lists five projects until asked for all, leaving out the selected one")
    func projectListIsLimited() {
        let model = makeModel()
        model.discoveredProjects = (0..<8).map { index in
            DiscoveredProject(
                url                : URL(fileURLWithPath: "/Projects/App\(index)"),
                name               : "App\(index)",
                gitRemote          : nil,
                source             : .codex,
                recentSessionCount : index,
                recentSessionTitles: []
            )
        }
        model.selectedWorkspaceURL = URL(fileURLWithPath: "/Projects/App0")

        #expect(model.listedProjects(limit: OnboardingViewModel.collapsedProjectLimit).map(\.name) == ["App1", "App2", "App3", "App4", "App5"])
        #expect(model.listedProjects(limit: nil).count == 7)
    }
}
#endif
