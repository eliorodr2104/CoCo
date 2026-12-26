#if os(macOS)
import AppKit
import Foundation
import Observation
import SwiftUI

/// Composition-root container sharing live ACP, diagnostics, permission, preferences, and
/// appearance services across windows and the macOS Settings scene.
@Observable
@MainActor
final class AppServices {

    let diagnostics     : ProviderDiagnosticsStore
    let permissionPolicy: ProviderPermissionPolicy
    let permissionBridge: ProviderPermissionBridge
    let acpRegistry     : ProviderRegistry
    let preferencesStore : PreferencesStore
    let shortcutStore    : ShortcutBindingsStore
    let conversationStore: DurableConversationStore
    let usageLedger      : UsageLedger
    /// Turns read from other apps' sessions, kept apart so they can be told and removed on their own.
    let importedUsage    : UsageLedger
    let sessionReader    : LocalSessionReader
    let attachmentStore  : AttachmentStore
    /// The servers chats can go to, one for each `APIProfileKind`.
    let apiProfiles      : [CLIProxyStore]
    /// The app's own next version.
    let updates          : UpdateModel
    let appearanceTransition = AppearanceTransition()
    #if DEBUG
    let debugPreview = DebugPreviewState()
    #endif

    var isOnboardingPresented: Bool = false

    /// Lets the main window deep-link into a Settings pane.
    var requestedSettingsTab: SettingsTab?

    var appPreferences: AppPreferences = AppPreferences()
    var shortcuts     : [ShortcutAction: ShortcutBinding] = ShortcutBindingsStore.defaults

    var showsUsageOnNewChat: Bool { appPreferences.showsUsageOnNewChat }

    // Active global preferences synced between onboarding, Settings, and ShellView.
    var activeTheme               : CoCoTheme = .graphite
    var appearanceChoice          : OnboardingViewModel.AppearanceChoice = .system
    var activeEditorFontFamily    : EditorFontFamily = .sfMono
    var activeEditorFontSize      : Int = 13
    var activeEditorLineSpacing   : OnboardingViewModel.LineSpacing = .standard
    var allowSafeReads            : Bool = false

    // Scoped ConversationPreferences (`COCO-008`).
    var devicePreferences            : ConversationPreferences = ConversationPreferences()
    var projectOverrides             : [UUID: ProjectSettingsOverride] = [:]
    var knownProjects                : [SidebarProject] = []
    /// Projects added from Settings that the sidebar has not adopted yet.
    var projectsAwaitingSidebar      : [SidebarProject] = []
    var didRecoverPreferencesFromFile  : Bool = false
    var didRecoverConversationsFromFile: Bool = false
    var conversationPersistenceError   : String?

    /// The newest plan limits each provider gave, for this launch only.
    private(set) var planLimits: [ModelProvider: ProviderLimits] = [:]

    /// Models learned from a provider during this launch.
    private(set) var discoveredModels: [ModelProvider: [ModelInfo]] = [:]

    /// What an empty chat shows of the usage history, `nil` when it is turned off or there is too little.
    var usageDigest: UsageDigest?

    /// Everything read at launch is in place.
    private(set) var isRestored = false

    /// The dashboard comes up from below once per launch.
    @ObservationIgnored
    var hasShownUsage = false

    private let codexLimits = CodexLimitsReader()

    @ObservationIgnored
    private var stateFile: PreservedJSONFile

    @ObservationIgnored
    private var writes = SerialTasks()

    /// Reads what earlier launches stored. Wait for it before replacing any of that.
    @ObservationIgnored
    private(set) var restoration: Task<Void, Never>?

    var activeEditorLineSpacingPts: CGFloat {
        activeEditorLineSpacing.points
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceChoice {
        case .system: nil
        case .dark:   .dark
        case .light:  .light
        }
    }

    init(
        diagnostics     : ProviderDiagnosticsStore = ProviderDiagnosticsStore(),
        permissionPolicy: ProviderPermissionPolicy = ProviderPermissionPolicy(
            storageURL: CoCoAppSupport.fileURL(named: "permission-rules.json")
        ),
        permissionBridge: ProviderPermissionBridge? = nil,
        acpRegistry     : ProviderRegistry? = nil,
        profileStore    : ProviderProfileStore = ProviderProfileStore(),
        mcpStore        : MCPServerStore = MCPServerStore(),
        preferencesStore : PreferencesStore = PreferencesStore(),
        shortcutStore    : ShortcutBindingsStore = ShortcutBindingsStore(),
        conversationStore: DurableConversationStore = DurableConversationStore(),
        usageLedger      : UsageLedger = UsageLedger(),
        importedUsage    : UsageLedger = UsageLedger(fileURL: CoCoAppSupport.fileURL(named: "usage-imported.json")),
        sessionReader    : LocalSessionReader = LocalSessionReader(),
        attachmentStore  : AttachmentStore = AttachmentStore(folder: CoCoAppSupport.fileURL(named: "Attachments")),
        cliProxy         : CLIProxyStore? = nil,
        updates          : UpdateModel? = nil,
        stateURL         : URL? = CoCoAppSupport.fileURL(named: "onboarding-state.json")
    ) {
        let bridge = permissionBridge ?? ProviderPermissionBridge()
        let proxy       = cliProxy ?? CLIProxyStore()
        let apiProfiles = APIProfileKind.allCases.map { $0 == proxy.kind ? proxy : proxy.sibling($0) }
        let cliProxyRef = apiProfiles.first { $0.kind == .cliProxy }
        let registry    = acpRegistry ?? ProviderRegistry(
            permissionHandler        : bridge,
            diagnostics              : diagnostics,
            profileStore             : profileStore,
            mcpStore                 : mcpStore,
            onCLIProxyStateTransition: { [weak cliProxyRef] in
                Task { @MainActor in
                    await cliProxyRef?.refreshLimits(force: true)
                }
            }
        )
        self.diagnostics      = diagnostics
        self.permissionPolicy = permissionPolicy
        self.permissionBridge = bridge
        self.acpRegistry      = registry
        self.preferencesStore  = preferencesStore
        self.shortcutStore     = shortcutStore
        self.conversationStore = conversationStore
        self.usageLedger       = usageLedger
        self.importedUsage     = importedUsage
        self.sessionReader     = sessionReader
        self.attachmentStore   = attachmentStore
        self.updates           = updates ?? UpdateModel()
        self.apiProfiles       = apiProfiles
        for profile in apiProfiles {
            profile.onChange = { [kind = profile.kind] in await registry.setAPIProfile($0, for: kind) }
        }

        var initialAllowSafeReads = false
        var stateFile = PreservedJSONFile(url: stateURL)
        let decoded   = stateFile.read(OnboardingViewModel.PersistedState.self)
        self.stateFile = stateFile
        if let decoded {
            self.activeTheme            = decoded.selectedTheme ?? .graphite
            self.appearanceChoice       = decoded.appearanceChoice ?? .system
            self.activeEditorFontFamily = decoded.editorFontFamily ?? .sfMono
            self.activeEditorFontSize   = min(
                max(decoded.editorFontSize ?? 13, OnboardingViewModel.editorFontSizeRange.lowerBound),
                OnboardingViewModel.editorFontSizeRange.upperBound
            )
            self.activeEditorLineSpacing = decoded.editorLineSpacing ?? .standard
            initialAllowSafeReads        = decoded.defaultPermissionMode == .allowSafeReads
            self.allowSafeReads          = initialAllowSafeReads
        }

        restoration = Task {
            await registry.loadPersistedState()
            for profile in apiProfiles { await profile.load() }
            if let cliProxyStore = apiProfiles.first(where: { $0.kind == .cliProxy }),
               cliProxyStore.configuration.hasUsableManagementKey {
                cliProxyStore.startLimitsPolling()
            }
            if stateURL != nil,
               let cliProxyStore = apiProfiles.first(where: { $0.kind == .cliProxy }),
               cliProxyStore.configuration.isInUse,
               cliProxyStore.configuration.strandedKeyOrigin == nil,
               (cliProxyStore.configuration.modelIDs ?? []).isEmpty {
                Task { await cliProxyStore.probe() }
            }
            await permissionPolicy.load()
            await permissionPolicy.setAllowsSafeReads(initialAllowSafeReads)
            let loaded = await preferencesStore.load()
            let malformed = await preferencesStore.didRecoverFromMalformedFile()
            self.devicePreferences = loaded.device
            self.projectOverrides = loaded.overrides
            self.didRecoverPreferencesFromFile = malformed
            self.appPreferences = await preferencesStore.appPreferences()
            self.shortcuts = await shortcutStore.load()
            await self.refreshUsageDigest()
            self.isRestored = true
        }
    }

    func applyPreferences(
        theme          : CoCoTheme,
        fontFamily     : EditorFontFamily,
        fontSize       : Int,
        lineSpacingPts : CGFloat,
        allowSafeReads : Bool
    ) {
        activeTheme            = theme
        activeEditorFontFamily = fontFamily
        activeEditorFontSize   = fontSize
        if let match = OnboardingViewModel.LineSpacing.allCases.first(where: { $0.points == lineSpacingPts }) {
            activeEditorLineSpacing = match
        }
        self.allowSafeReads = allowSafeReads
        Task {
            await permissionPolicy.setAllowsSafeReads(allowSafeReads)
        }
    }

    func applyAppearance() {
        let target: NSAppearance? = switch appearanceChoice {
        case .system: nil
        case .dark:   NSAppearance(named: .darkAqua)
        case .light:  NSAppearance(named: .aqua)
        }
        if NSApplication.shared.appearance?.name != target?.name {
            NSApplication.shared.appearance = target
        }
        for window in NSApplication.shared.windows where window.appearance != nil {
            window.appearance = nil
        }
    }

    func persistDeviceAppearanceAndEditor() {
        var existing = stateFile.read(OnboardingViewModel.PersistedState.self)
            ?? OnboardingViewModel.PersistedState(
                isCompleted: false,
                skipped    : false
            )
        existing.selectedTheme         = activeTheme
        existing.appearanceChoice      = appearanceChoice
        existing.editorFontFamily      = activeEditorFontFamily
        existing.editorFontSize        = activeEditorFontSize
        existing.editorLineSpacing     = activeEditorLineSpacing
        existing.defaultPermissionMode = allowSafeReads ? .allowSafeReads : .askEveryTime
        // Keep in-memory state usable if persistence fails.
        try? stateFile.write(existing)
        Task {
            await permissionPolicy.setAllowsSafeReads(allowSafeReads)
        }
    }

    func saveDevicePreferences(_ preferences: ConversationPreferences) {
        devicePreferences = preferences
        writes.add { [preferencesStore] in
            try? await preferencesStore.saveDevice(preferences)
        }
    }

    func saveProjectOverride(_ override: ProjectSettingsOverride) {
        if override.isEmpty {
            projectOverrides.removeValue(forKey: override.projectID)
        } else {
            projectOverrides[override.projectID] = override
        }
        writes.add { [preferencesStore] in
            try? await preferencesStore.saveOverride(override)
        }
    }

    func saveAppPreferences(_ preferences: AppPreferences) {
        appPreferences = preferences
        writes.add { [preferencesStore] in
            try? await preferencesStore.saveApp(preferences)
        }
        Task {
            await refreshUsageDigest()
        }
    }

    func isProviderEnabled(_ provider: ModelProvider) -> Bool {
        appPreferences.modelVisibility.isProviderEnabled(provider)
    }

    func setProvider(_ provider: ModelProvider, enabled: Bool) {
        var preferences = appPreferences
        preferences.modelVisibility.setProvider(provider, enabled: enabled)
        saveAppPreferences(preferences)
    }

    func isModelEnabled(_ modelID: String, for provider: ModelProvider) -> Bool {
        appPreferences.modelVisibility.isModelEnabled(modelID, for: provider)
    }

    func setModel(_ modelID: String, for provider: ModelProvider, enabled: Bool) {
        var preferences = appPreferences
        preferences.modelVisibility.setModel(modelID, for: provider, enabled: enabled)
        saveAppPreferences(preferences)
    }

    func enableAllModels(for provider: ModelProvider) {
        var preferences = appPreferences
        preferences.modelVisibility.enableAllModels(for: provider)
        saveAppPreferences(preferences)
    }

    func noteDiscoveredModels(_ models: [ModelInfo], for provider: ModelProvider) {
        guard !models.isEmpty, discoveredModels[provider] != models else { return }
        discoveredModels[provider] = models
    }

    func knownModels(for provider: ModelProvider) -> [ModelInfo] {
        var result: [ModelInfo] = []
        var seen: Set<String> = []
        func append(_ models: [ModelInfo]) {
            for model in models where !model.id.isEmpty && seen.insert(model.id).inserted {
                result.append(model)
            }
        }

        append(discoveredModels[provider] ?? [])
        if let kind = APIProfileKind(provider: provider),
           let profile = apiProfiles.first(where: { $0.kind == kind }) {
            append(profile.configuration.offeredModels)
        }
        if provider == .codex || provider == .claudeCode,
           let cliProxy = cliProxyStore,
           cliProxy.configuration.isInUse,
           cliProxy.configuration.effectiveExportEnvKeyToCLIs {
            let routed = (cliProxy.configuration.modelIDs ?? [])
                + (cliProxy.limitsState.snapshot?.accounts.flatMap { $0.routedModels ?? [] } ?? [])
            append(routed.filter { ModelInfo.maker(of: $0) == provider }.map {
                ModelInfo(id: $0, efforts: ModelSelection.supportedEfforts(provider: provider, model: $0))
            })
        }
        append(ComposerViewModel.defaultCatalogues[provider] ?? [])
        append(provider.defaultModels.filter { !$0.isEmpty }.map {
            ModelInfo(id: $0, efforts: ModelSelection.supportedEfforts(provider: provider, model: $0))
        })
        return result
    }

    func discoverModels(for provider: ModelProvider) async -> [ModelInfo] {
        guard await acpRegistry.canPreopen(provider),
              await acpRegistry.supportsConnectTimeModelDiscovery(for: provider),
              let client = try? await acpRegistry.connect(provider: provider) else { return [] }
        let told = await client.sessionOptions(sessionID: "")
        let options: ProviderSessionOptions =
            (APIProfileKind(provider: provider) == nil || client is CLIProxyDirectClient)
                ? told
                : ProviderSessionOptions(permissionModes: told.permissionModes)
        guard !options.availableModels.isEmpty else { return [] }
        noteDiscoveredModels(options.availableModels, for: provider)
        return options.availableModels
    }

    func shortcut(for action: ShortcutAction) -> ShortcutBinding {
        shortcuts[action] ?? action.defaultBinding
    }

    /// Records a folder as a known project and queues it for the sidebar, keeping one ID for both.
    func addProject(folderURL: URL) {
        let folder = folderURL.standardizedFileURL
        guard !knownProjects.contains(where: { $0.folderURL?.standardizedFileURL.path == folder.path }) else {
            return
        }
        let project = SidebarProject(name: folder.lastPathComponent, folderURL: folder)
        knownProjects.append(project)
        projectsAwaitingSidebar.append(project)
    }

    func resetProjectOverride(for projectID: UUID) {
        projectOverrides.removeValue(forKey: projectID)
        writes.add { [preferencesStore] in
            try? await preferencesStore.resetOverride(for: projectID)
        }
    }

    /// The CLIProxyAPI store when present in `apiProfiles`.
    var cliProxyStore: CLIProxyStore? {
        apiProfiles.first { $0.kind == .cliProxy }
    }

    /// Waits for the saves of settings, servers and usage under way.
    func finishWrites() async {
        await writes.finish()
        await acpRegistry.finishWrites()
        for profile in apiProfiles { await profile.finishWrites() }
    }

    /// Counts a finished turn in the usage history and keeps the plan limits that came with it.
    func recordTurn(_ turn: ConversationTurn, _ measure: TurnMeasure) {
        if let limits = measure.usage?.limits {
            noteLimits(limits, of: turn.provider)
        }
        let requested = turn.model.flatMap { $0.isEmpty ? nil : $0 }
        writes.add { [usageLedger] in
            // A count that cannot be saved must not get in the way of the conversation.
            try? await usageLedger.record(
                provider: turn.provider,
                model   : requested ?? measure.usage?.model,
                seconds : measure.seconds,
                failed  : measure.failed,
                usage   : measure.usage
            )
        }
        Task { [writes] in
            await writes.finish()
            await refreshUsageDigest()
        }
        if turn.provider == .cliProxy
            || ((turn.provider == .codex || turn.provider == .claudeCode)
                && cliProxyStore?.configuration.hasUsableManagementKey == true) {
            Task { [weak proxy = cliProxyStore] in
                await proxy?.refreshLimits(force: true)
            }
        }
    }

    func noteLimits(_ limits: ProviderLimits, of provider: ModelProvider) {
        planLimits[provider] = limits.merged(with: planLimits[provider])
    }

    /// Reads Codex's plan limits for the empty chat; between two questions it repeats the last answer.
    func refreshCodexLimits() async {
        guard let profile = await acpRegistry.profile(for: .codex),
              let limits = await codexLimits.limits(for: profile) else { return }

        noteLimits(limits, of: .codex)
    }

    func repairMalformedPreferences() {
        devicePreferences = ConversationPreferences()
        projectOverrides = [:]
        didRecoverPreferencesFromFile = false
        writes.add { [preferencesStore, devicePreferences] in
            try? await preferencesStore.saveDevice(devicePreferences)
            try? await preferencesStore.repair()
        }
    }

    func effectivePreferences(for projectID: UUID?) -> ConversationPreferences {
        guard let projectID, let override = projectOverrides[projectID] else {
            return devicePreferences
        }
        return ConversationPreferences(
            bodyPointSize         : devicePreferences.bodyPointSize,
            fontFamily            : devicePreferences.fontFamily,
            showsTimes            : override.showsTimes ?? devicePreferences.showsTimes,
            opensToolSteps        : override.opensToolSteps ?? devicePreferences.opensToolSteps,
            sendsWithCommandReturn: override.sendsWithCommandReturn ?? devicePreferences.sendsWithCommandReturn
        )
    }

    static func makePreviewServices() -> AppServices {
        let services = AppServices(
            permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
            profileStore     : ProviderProfileStore(fileURL: nil),
            mcpStore         : MCPServerStore(fileURL: nil),
            preferencesStore : PreferencesStore(fileURL: nil),
            shortcutStore    : ShortcutBindingsStore(fileURL: nil),
            conversationStore: DurableConversationStore(storageURL: nil),
            usageLedger      : UsageLedger(fileURL: nil),
            importedUsage    : UsageLedger(fileURL: nil),
            attachmentStore  : AttachmentStore(folder: FileManager.default.temporaryDirectory.appending(path: "CoCo-Preview")),
            cliProxy         : CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil)),
            stateURL         : nil
        )
        services.knownProjects = [
            SidebarProject(name: "CoCo", folderURL: URL(fileURLWithPath: "/Users/developer/Projects/CoCo")),
            SidebarProject(name: "Docs", folderURL: URL(fileURLWithPath: "/Users/developer/Projects/Docs")),
        ]
        if let first = services.knownProjects.first {
            services.projectOverrides[first.id] = ProjectSettingsOverride(
                projectID             : first.id,
                preferredProvider     : .claudeCode,
                opensToolSteps        : true,
                showsTimes            : nil,
                sendsWithCommandReturn: nil
            )
        }
        return services
    }
}
#endif
