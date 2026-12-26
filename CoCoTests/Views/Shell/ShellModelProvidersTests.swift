#if os(macOS)
import AppKit
import Synchronization
import Testing
@testable import CoCo

/// Agents that are made up: none of this Mac's is looked for or started.
@MainActor
@Suite("Offered providers")
struct ShellModelProvidersTests {

    nonisolated static let profiles: [ModelProvider: ProviderProfile] = [
        .codex     : ProviderProfile(provider: .codex, executable: "/bin/sh", loginHint: "codex login"),
        // Without a command to sign in with, the chat is told in other words.
        .gemini    : ProviderProfile(provider: .gemini, executable: "/bin/sh"),
        .claudeCode: ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "/bin/sh"),
        .openCode  : ProviderProfile(provider: .openCode, executable: "/bin/coco-not-there"),
    ]

    func model(
        profiles: [ModelProvider: ProviderProfile] = ShellModelProvidersTests.profiles,
        watcher : ProviderAuthWatcher = ProviderAuthWatcher(markers: []),
        failure : @escaping @Sendable () -> ProviderError? = { nil }
    ) -> ShellModel {
        ShellModel(
            services: AppServices(
                permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
                acpRegistry      : ProviderRegistry(
                    profiles     : profiles,
                    clientFactory: { profile, _, _ in StubAgent(profile.provider, failure: failure()) }
                ),
                authWatcher      : watcher,
                preferencesStore : PreferencesStore(fileURL: nil),
                shortcutStore    : ShortcutBindingsStore(fileURL: nil),
                conversationStore: DurableConversationStore(storageURL: nil),
                usageLedger      : UsageLedger(fileURL: nil),
                importedUsage    : UsageLedger(fileURL: nil),
                attachmentStore  : AttachmentStore(folder: FileManager.default.temporaryDirectory.appending(path: "coco-providers-\(UUID().uuidString)")),
                cliProxy         : CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil)),
                terminals        : TerminalRegistry(engine: StubTerminalEngine()),
                stateURL         : nil
            )
        )
    }

    func waitUntil(_ isTrue: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(8)
        while ContinuousClock.now < deadline, !isTrue() {
            try? await Task.sleep(for: .milliseconds(10))
        }
        return isTrue()
    }

    /// Sends a message to `provider` in a chat of its own, and waits for its end.
    func ask(_ provider: ModelProvider, in model: ShellModel) async {
        let composer = model.conversation.composer
        composer.selectModel(ModelSelection(provider: provider, model: "m"))
        composer.typedDraft = "Hello"
        model.conversation.sendOrQueue()
        #expect(await waitUntil { !composer.isAnswering })
    }

    private func agent(
        _ provider: ModelProvider,
        _ status  : ProviderDiscoveryResult.Status = .ready,
        login     : ProviderDiscoveryResult.LoginStatus = .unknown,
        connection: ProviderConnectionState? = nil
    ) -> ProviderAgent {
        ProviderAgent(
            result: ProviderDiscoveryResult(
                provider    : provider,
                bridge      : .acp,
                displayName : provider.title,
                executable  : provider.rawValue,
                resolvedPath: nil,
                status      : status,
                loginStatus : login
            ),
            connection: connection
        )
    }

    // MARK: - The rule

    @Test("Agents that are here are offered unless one is known to be signed out; an unknown login hides nothing")
    func agents() {
        let agents: [ModelProvider: ProviderAgent] = [
            .antigravity: agent(.antigravity, login: .required),
            .claudeCode : agent(.claudeCode),
            .codex      : agent(.codex),
            .openCode   : agent(.openCode, .missing),
            .mistral    : agent(.mistral, .inaccessible),
            .kimi       : agent(.kimi, login: .authenticated),
            .gemini     : agent(.gemini, connection: .failed(reason: "ACP error (-32000): Authentication required")),
            .openAIAPI  : agent(.openAIAPI, .unsupported),
        ]
        #expect(ShellModel.offeredProviders(agents: agents, signedOut: [], servers: [:]) == [.claudeCode, .codex, .kimi])
        #expect(ShellModel.offeredProviders(agents: agents, signedOut: [.codex], servers: [:]) == [.claudeCode, .kimi])
        #expect(ShellModel.offeredProviders(agents: [:], signedOut: [], servers: [:]).isEmpty)
    }

    @Test("Until the agents were looked for all of them are offered, but no server")
    func notLookedYet() {
        let offered = ShellModel.offeredProviders(agents: nil, signedOut: [.codex], servers: [:])
        #expect(offered == ModelProvider.allCases.filter { APIProfileKind(provider: $0) == nil && $0 != .codex })
    }

    @Test("A server is offered when it is on, has an address and has the key it needs, given for that address")
    func servers() {
        func isOffered(_ kind: APIProfileKind, _ change: (inout CLIProxyConfiguration) -> Void = { _ in }) -> Bool {
            var settings = CLIProxyConfiguration()
            settings.isEnabled     = true
            settings.baseURLString = "https://one.example"
            change(&settings)
            return ShellModel.offeredProviders(agents: [:], signedOut: [], servers: [kind: settings]) == [kind.provider]
        }
        #expect(isOffered(.ollama))
        #expect(!isOffered(.ollama) { $0.isEnabled = false })
        #expect(!isOffered(.ollama) { $0.baseURLString = "" })
        #expect(!isOffered(.ollama) { $0.keyOrigin = "https://two.example" })
        #expect(!isOffered(.openRouter))
        #expect(isOffered(.openRouter) { $0.keyOrigin = $0.endpoint?.origin })
    }

    // MARK: - Over time

    @Test("What is on this Mac is offered once it was looked for, and the choice that is made stays")
    func refresh() async {
        let model  = model()
        let chosen = ModelSelection(provider: .openCode, model: "m")
        model.conversation.composer.selectModel(chosen)
        await model.refreshProviders()
        #expect(model.conversation.composer.offeredProviders == [.claudeCode, .codex, .gemini])
        #expect(model.conversation.composer.modelSelection == chosen)
    }

    @Test("With no agent here nothing is offered, and the choice that is made stays")
    func none() async {
        let model  = model(profiles: [:])
        let chosen = model.conversation.composer.modelSelection
        await model.refreshProviders()
        #expect(model.conversation.composer.offeredProviders.isEmpty)
        #expect(model.conversation.composer.modelSelection == chosen)
    }

    @Test("An agent that says nobody is signed in is offered again once it answers, and its chat keeps it", arguments: [ModelProvider.codex, .gemini])
    func signedOutInAChat(provider: ModelProvider) async {
        let folder = FileManager.default.temporaryDirectory
        let isOut  = Mutex(true)
        let model  = model { isOut.withLock { $0 } ? .signInRequired(provider) : nil }
        let composer = model.conversation.composer
        ShellBench.openChat(in: folder, of: model)
        await model.refreshProviders()
        #expect(composer.offeredProviders.contains(provider))

        await ask(provider, in: model)
        #expect(await waitUntil { !composer.offeredProviders.contains(provider) })
        #expect(composer.modelSelection.provider == provider)
        #expect(composer.offeredProviders.contains(.claudeCode))
        // Looking again starts nothing, so it learns nothing of the login.
        await model.refreshProviders()
        #expect(!composer.offeredProviders.contains(provider))

        isOut.withLock { $0 = false }
        await ask(provider, in: model)
        #expect(await waitUntil { composer.offeredProviders.contains(provider) })
    }

    @Test("A failure that is not about the login hides nothing")
    func otherFailure() async {
        let model = model { .rpcError(code: ProviderError.toolFailure, message: "Sign in to the VPN") }
        ShellBench.openChat(in: FileManager.default.temporaryDirectory, of: model)
        await model.refreshProviders()
        await ask(.codex, in: model)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(model.signedOutProviders.isEmpty)
        #expect(model.conversation.composer.offeredProviders.contains(.codex))
    }

    @Test("Signed in again in Settings, or started another way there, an agent is offered on coming back", arguments: [false, true])
    func settledInSettings(isChanged: Bool) async {
        let model    = model()
        let registry = model.services.acpRegistry
        await model.refreshProviders()
        model.signedOutProviders = [.codex]
        await model.refreshProviders()
        #expect(!model.conversation.composer.offeredProviders.contains(.codex))

        if isChanged {
            await #expect(throws: Never.self) {
                try await registry.setProfile(ProviderProfile(provider: .codex, executable: "/bin/zsh"))
            }
        } else {
            await ProviderListModel(registry: registry, diagnostics: model.services.diagnostics, settling: .zero).test(.codex)
        }
        // A real window keeps AppKit/ViewBridge observers from asserting on a nil sender.
        let window = NSWindow()
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        #expect(await waitUntil { model.conversation.composer.offeredProviders.contains(.codex) })
        await registry.disconnectAll()
    }

    @Test("The picker's way to Settings leads to the providers")
    func settings() {
        let model = model()
        NotificationCenter.default.post(name: ComposerModelPopover.providersRequested, object: nil)
        #expect(model.services.requestedSettingsTab == .providers)
    }
}
#endif
