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
            services: .isolated(),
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

    @Test("Direct API keys can be saved, and are never told as ready while no chat can use them")
    func directProvidersAreNotReady() {
        let model = makeModel()
        model.savedAPIKeyProviders            = [.openAIAPI, .anthropic]
        model.handshakeByProvider[.openAIAPI] = .ready(agentName: nil)
        #expect(model.readyCount == 0 && model.completedStageCount == 0)
        #expect(model.tileState(for: .openAIAPI) == .setUp)
        #expect(model.tileState(for: .anthropic) == .keySaved)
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

    @Test("Left and right visit all eight providers in reading order and wrap")
    func horizontalNavigation() {
        let model = makeModel()
        var visited = [model.focusedProvider]
        for _ in 1..<8 {
            model.moveFocus(by: 1)
            visited.append(model.focusedProvider)
        }
        #expect(
            visited == [
                .claudeCode, .codex, .antigravity, .mistral,
                .openRouter, .kimi, .openCode, .cliProxy,
            ]
        )
        #expect(OnboardingViewModel.secondaryProviders.map(\.title) == ["OpenRouter", "Kimi", "OpenCode", "CLIProxyAPI"])

        model.moveFocus(by: 1)
        #expect(model.focusedProvider == .claudeCode)
        model.moveFocus(by: -1)
        #expect(model.focusedProvider == .cliProxy)
    }

    @Test(
        "Down moves to the tile below, and stays in the last row",
        arguments: [
            (ModelProvider.claudeCode, ModelProvider.openRouter),
            (.codex, .kimi),
            (.antigravity, .openCode),
            (.mistral, .cliProxy),
            (.kimi, .kimi),
        ]
    )
    func downNavigation(
        start   : ModelProvider,
        expected: ModelProvider
    ) {
        #expect(focusPath(from: start) { $0.moveFocusToRow(below: true) } == expected)
    }

    @Test(
        "Up moves to the tile above, and stays in the first row",
        arguments: [
            (ModelProvider.openRouter, ModelProvider.claudeCode),
            (.kimi, .codex),
            (.openCode, .antigravity),
            (.cliProxy, .mistral),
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
        #expect(!model.hover(.kimi, pointer: .zero))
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
        #expect(model.headlineText == "1 agent found on this Mac")

        model.handshakeByProvider[.claudeCode] = .ready(agentName: nil)
        #expect(model.tileState(for: .claudeCode) == .verified)
        #expect(model.headlineText == "1 verified")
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
        model.selectProvider(.cliProxy)
        model.handshakeByProvider[.cliProxy] = .checking
        model.goBack()
        #expect(model.tileState(for: .cliProxy) == .notSetUp)
    }

    // MARK: - Nothing connected

    @Test("The onboarding goes on to its end with nothing connected, and says that this is fine")
    func connectingIsOptional() {
        let model = makeModel()
        #expect(model.readyCount == 0)
        #expect(model.headlineText == "Set up an agent now, or continue and do it later.")
        #expect(model.footerAction == .openWorkspace && model.isFooterActionEnabled)

        // One that was looked at and left as it was changes nothing.
        model.selectProvider(.kimi)
        model.goBack()
        #expect(model.footerAction == .openWorkspace && model.isFooterActionEnabled)

        model.goToWorkspace()
        #expect(model.footerAction == .openAppearance && model.isFooterActionEnabled)
        model.goToTheme()
        #expect(model.footerAction == .start && model.isFooterActionEnabled)
        model.complete(skipped: false)
        #expect(model.isCompleted)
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
