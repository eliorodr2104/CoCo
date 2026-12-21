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
    let permissionPolicy: ACPPermissionPolicy
    let permissionBridge: ACPPermissionBridge
    let acpRegistry     : ACPProviderRegistry
    let preferencesStore : PreferencesStore
    let shortcutStore    : ShortcutBindingsStore
    let conversationStore: DurableConversationStore
    let appearanceTransition = AppearanceTransition()

    var isOnboardingPresented: Bool = false

    /// Lets the main window deep-link into a Settings pane.
    var requestedSettingsTab: CoCoSettingsView.SettingsTab?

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

    @ObservationIgnored
    private var conversationPersistTask: Task<Void, Never>?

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
        permissionPolicy: ACPPermissionPolicy = ACPPermissionPolicy(
            storageURL: CoCoAppSupport.fileURL(named: "permission-rules.json")
        ),
        permissionBridge: ACPPermissionBridge? = nil,
        profileStore    : ProviderProfileStore = ProviderProfileStore(),
        mcpStore        : MCPServerStore = MCPServerStore(),
        preferencesStore : PreferencesStore = PreferencesStore(),
        shortcutStore    : ShortcutBindingsStore = ShortcutBindingsStore(),
        conversationStore: DurableConversationStore = DurableConversationStore()
    ) {
        let bridge = permissionBridge ?? ACPPermissionBridge()
        let registry = ACPProviderRegistry(
            permissionHandler: bridge,
            diagnostics      : diagnostics,
            profileStore     : profileStore,
            mcpStore         : mcpStore
        )
        self.diagnostics      = diagnostics
        self.permissionPolicy = permissionPolicy
        self.permissionBridge = bridge
        self.acpRegistry      = registry
        self.preferencesStore  = preferencesStore
        self.shortcutStore     = shortcutStore
        self.conversationStore = conversationStore

        var initialAllowSafeReads = false
        let stateURL = CoCoAppSupport.fileURL(named: "onboarding-state.json")
        if let data = try? Data(contentsOf: stateURL),
           let decoded = try? JSONDecoder().decode(OnboardingViewModel.PersistedState.self, from: data) {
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
            await permissionPolicy.load()
            await permissionPolicy.setAllowsSafeReads(initialAllowSafeReads)
            let loaded = await preferencesStore.load()
            let malformed = await preferencesStore.didRecoverFromMalformedFile()
            self.devicePreferences = loaded.device
            self.projectOverrides = loaded.overrides
            self.didRecoverPreferencesFromFile = malformed
            self.appPreferences = await preferencesStore.appPreferences()
            self.shortcuts = await shortcutStore.load()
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
        let stateURL = CoCoAppSupport.fileURL(named: "onboarding-state.json")
        var existing: OnboardingViewModel.PersistedState
        if let data = try? Data(contentsOf: stateURL),
           let decoded = try? JSONDecoder().decode(OnboardingViewModel.PersistedState.self, from: data) {
            existing = decoded
        } else {
            existing = OnboardingViewModel.PersistedState(
                isCompleted          : false,
                skipped              : false,
                defaultPermissionMode: nil,
                appearanceChoice     : nil,
                selectedTheme        : nil,
                apiEndpoints         : nil,
                editorFontFamily     : nil,
                editorFontSize       : nil,
                editorLineSpacing    : nil
            )
        }
        existing.selectedTheme         = activeTheme
        existing.appearanceChoice      = appearanceChoice
        existing.editorFontFamily      = activeEditorFontFamily
        existing.editorFontSize        = activeEditorFontSize
        existing.editorLineSpacing     = activeEditorLineSpacing
        existing.defaultPermissionMode = allowSafeReads ? .allowSafeReads : .askEveryTime
        do {
            try CoCoAppSupport.ensureParentDirectory(for: stateURL)
            let data = try JSONEncoder().encode(existing)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            // Keep in-memory state usable if persistence fails.
        }
        Task {
            await permissionPolicy.setAllowsSafeReads(allowSafeReads)
        }
    }

    func saveDevicePreferences(_ preferences: ConversationPreferences) {
        devicePreferences = preferences
        Task {
            try? await preferencesStore.saveDevice(preferences)
        }
    }

    func saveProjectOverride(_ override: ProjectSettingsOverride) {
        if override.isEmpty {
            projectOverrides.removeValue(forKey: override.projectID)
        } else {
            projectOverrides[override.projectID] = override
        }
        Task {
            try? await preferencesStore.saveOverride(override)
        }
    }

    func saveAppPreferences(_ preferences: AppPreferences) {
        appPreferences = preferences
        Task {
            try? await preferencesStore.saveApp(preferences)
        }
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
        Task {
            try? await preferencesStore.resetOverride(for: projectID)
        }
    }

    /// Debounces atomic writes of conversation state and surfaces any disk failure.
    func scheduleConversationPersist(
        _ buildSnapshot: @escaping @MainActor () async -> PersistedConversationSnapshot?
    ) {
        guard conversationStore.storageURL != nil else { return }

        conversationPersistTask?.cancel()
        conversationPersistTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self, let snapshot = await buildSnapshot() else { return }

            do {
                try await self.conversationStore.save(snapshot)
                self.conversationPersistenceError = nil
            } catch {
                self.conversationPersistenceError = error.localizedDescription
            }
        }
    }

    func repairMalformedPreferences() {
        devicePreferences = ConversationPreferences()
        projectOverrides = [:]
        didRecoverPreferencesFromFile = false
        Task {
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
            permissionPolicy : ACPPermissionPolicy(storageURL: nil),
            preferencesStore : PreferencesStore(fileURL: nil),
            shortcutStore    : ShortcutBindingsStore(fileURL: nil),
            conversationStore: DurableConversationStore(storageURL: nil)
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
