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
    /// Hears of what may have signed somebody in to an agent, or out of it.
    let authWatcher     : any ProviderAuthWatching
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
    /// Every terminal of every chat.
    let terminals        : TerminalRegistry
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
    /// Deletes a project's chats and takes it out of the sidebar. Until the shell sets it, Settings removes nothing.
    @ObservationIgnored
    var onRemoveProject              : ((UUID) -> Void)?
    var didRecoverPreferencesFromFile  : Bool = false
    var didRecoverConversationsFromFile: Bool = false
    var conversationPersistenceError   : String?

    /// The newest plan limits each provider gave, for this launch only.
    private(set) var planLimits: [ModelProvider: ProviderLimits] = [:]

    /// What an empty chat shows of the usage history, `nil` when it is turned off or there is too little.
    var usageDigest: UsageDigest?

    /// Everything read at launch is in place.
    private(set) var isRestored = false

    private let codexLimits = CodexLimitsReader()

    @ObservationIgnored
    private var stateFile: PreservedJSONFile

    @ObservationIgnored
    private var writes = SerialTasks()

    /// Reads what earlier launches stored. Wait for it before replacing any of that.
    @ObservationIgnored
    private(set) var restoration: Task<Void, Never>?

    /// The font of all code. What is set of it in onboarding too is kept with that, and the rest in `appPreferences`.
    var editorTypography: EditorTypography {
        EditorTypography(
            family       : activeEditorFontFamily,
            size         : activeEditorFontSize,
            lineSpacing  : activeEditorLineSpacing.points,
            usesLigatures: appPreferences.editor.usesLigatures
        )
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
        // The app gives it the files to watch. Tests and previews leave those of this Mac alone.
        authWatcher     : any ProviderAuthWatching = ProviderAuthWatcher(markers: []),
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
        terminals        : TerminalRegistry = TerminalRegistry(engine: SwiftTermEngine()),
        updates          : UpdateModel? = nil,
        stateURL         : URL? = CoCoAppSupport.fileURL(named: "onboarding-state.json")
    ) {
        let bridge = permissionBridge ?? ProviderPermissionBridge()
        let proxy  = cliProxy ?? CLIProxyStore()
        let registry = acpRegistry ?? ProviderRegistry(
            permissionHandler: bridge,
            diagnostics      : diagnostics,
            profileStore     : profileStore,
            mcpStore         : mcpStore,
            onProxyTransition: { [weak proxy] in await proxy?.noteAccountTransition() }
        )
        self.diagnostics      = diagnostics
        self.permissionPolicy = permissionPolicy
        self.permissionBridge = bridge
        self.acpRegistry      = registry
        self.authWatcher      = authWatcher
        self.preferencesStore  = preferencesStore
        self.shortcutStore     = shortcutStore
        self.conversationStore = conversationStore
        self.usageLedger       = usageLedger
        self.importedUsage     = importedUsage
        self.sessionReader     = sessionReader
        self.attachmentStore   = attachmentStore
        self.terminals         = terminals
        self.updates           = updates ?? UpdateModel()
        let apiProfiles = APIProfileKind.allCases.map { $0 == proxy.kind ? proxy : proxy.sibling($0) }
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

    /// Turns an agent on or off. One that is off is not offered to chats; those it already answers in go on.
    func setAgent(_ provider: ModelProvider, isEnabled: Bool) {
        var preferences = appPreferences
        if isEnabled {
            preferences.disabledProviders.remove(provider)
        } else {
            preferences.disabledProviders.insert(provider)
        }
        guard preferences != appPreferences else { return }

        saveAppPreferences(preferences)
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

    /// Forgets a project with its chats and overrides. Its folder is left alone.
    func removeProject(_ projectID: UUID) {
        guard let onRemoveProject else { return }

        onRemoveProject(projectID)
        // The sidebar's own list only comes back while the main window is open.
        knownProjects.removeAll { $0.id == projectID }
        projectsAwaitingSidebar.removeAll { $0.id == projectID }
        resetProjectOverride(for: projectID)
    }

    func resetProjectOverride(for projectID: UUID) {
        projectOverrides.removeValue(forKey: projectID)
        writes.add { [preferencesStore] in
            try? await preferencesStore.resetOverride(for: projectID)
        }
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
    }

    func noteLimits(_ limits: ProviderLimits, of provider: ModelProvider) {
        planLimits[provider] = limits.merged(with: planLimits[provider])
    }

    /// Reads Codex's plan limits for `Context & Usage`; between two questions it repeats the last answer.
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
