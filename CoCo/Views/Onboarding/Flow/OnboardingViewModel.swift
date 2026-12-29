#if os(macOS)
import AppKit
import Foundation
import Observation
import SwiftUI

/// Coordinates onboarding discovery, `⌘+Tab`-style provider switching, provider-specific setup
/// flows (CLI/ACP, API key, local Ollama server), and onboarding setup sections (`COCO-007`).
@Observable
@MainActor
final class OnboardingViewModel {

    enum Phase: Equatable {
        case switcher
        case detail(ModelProvider)
        case workspace
        /// Setting up MCP servers, reached from `workspace` and part of its stage.
        case mcp
        case theme
    }

    /// The three sequential onboarding stages shown in the footer indicator.
    enum Stage: Int, CaseIterable, Identifiable {
        case agents
        case workspace
        case appearance

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .agents:     "Agents"
            case .workspace:  "Workspace & Tools"
            case .appearance: "Appearance & Editor"
            }
        }
    }

    enum SetupMode: Equatable {
        case cli
        case api
        case localServer
    }

    enum HandshakeState: Equatable {
        case idle
        case checking
        case ready(agentName: String?)
        case needsLogin(message: String)
        case failed(message: String)
    }

    enum AppearanceChoice: String, CaseIterable, Sendable, Codable, Identifiable {
        case system
        case dark
        case light

        var id: String { rawValue }

        var title: String {
            switch self {
            case .system: "System"
            case .dark:   "Dark"
            case .light:  "Light"
            }
        }
    }

    enum DefaultPermissionMode: String, CaseIterable, Sendable, Codable, Identifiable {
        case askEveryTime
        case allowSafeReads

        var id: String { rawValue }

        var title: String {
            switch self {
            case .askEveryTime:   "Ask every time"
            case .allowSafeReads: "Allow safe reads"
            }
        }
    }

    enum LineSpacing: String, CaseIterable, Sendable, Codable, Identifiable {
        case compact
        case standard
        case relaxed

        var id: String { rawValue }

        var title: String {
            switch self {
            case .compact:  "Compact"
            case .standard: "Default"
            case .relaxed:  "Relaxed"
            }
        }

        /// Extra leading between code lines, in points.
        var points: CGFloat {
            switch self {
            case .compact:  1
            case .standard: 3
            case .relaxed:  7
            }
        }
    }

    struct PersistedState: Sendable, Codable {
        var isCompleted          : Bool
        var skipped              : Bool
        var defaultPermissionMode: DefaultPermissionMode?
        var appearanceChoice     : AppearanceChoice?
        var selectedTheme        : CoCoTheme?
        var apiEndpoints         : [String: String]?
        var editorFontFamily     : EditorFontFamily?
        var editorFontSize       : Int?
        var editorLineSpacing    : LineSpacing?
    }

    static let editorFontSizeRange = 11...18

    static let primaryProviders: [ModelProvider] = [
        .claudeCode,
        .codex,
        .antigravity,
        .mistral,
    ]

    static let secondaryProviders: [ModelProvider] = [
        .openRouter,
        .kimi,
        .openCode,
        .cliProxy,
    ]

    /// Every provider on the welcome screen, in keyboard order.
    static let allProviders = primaryProviders + secondaryProviders

    /// Projects listed before "Show All", unless a tall window has room for more.
    static let collapsedProjectLimit = 5

    let services: AppServices

    var phase               : Phase = .switcher
    var focusedProvider     : ModelProvider = .claudeCode
    var profiles            : [ModelProvider: ProviderProfile] = [:]
    var discoveryByProvider : [ModelProvider: ProviderDiscoveryResult] = [:]
    var handshakeByProvider : [ModelProvider: HandshakeState] = [:]
    /// How far the adapters being connected are; read it through `acpSetup(of:)`.
    var adapterStateByProvider: [ModelProvider: ACPSetupPhase] = [:]
    var installedACPAdapterPaths: [ModelProvider: String] = [:]
    /// Asks before the adapter offered on the provider's screen is installed.
    var isACPInstallConfirmPresented = false
    var selectedWorkspaceURL: URL?
    var isCompleted         : Bool = false
    var isScanning          : Bool = false

    // API & local server setup state (secrets stay strictly in Keychain).
    var apiKeyDrafts        : [ModelProvider: String] = [:]
    var savedAPIKeyProviders: Set<ModelProvider> = []
    /// What was typed. An API profile takes its own once it is saved.
    var apiEndpoints        : [ModelProvider: String] = [:]

    // Onboarding setup sections.
    var discoveredProjects      : [DiscoveredProject] = []
    var isFindingProjects       : Bool = false
    var defaultPermissionMode   : DefaultPermissionMode = .askEveryTime
    var configuredMCPServers    : [MCPServerConfig] = []
    /// The server being written. It survives leaving the screen, until it is saved or cleared.
    var mcpDraft                : MCPServerDraft = MCPServerDraft() {
        didSet {
            if mcpDraft != oldValue {
                mcpProblem = nil
            }
        }
    }
    var mcpProblem              : MCPServerDraft.Problem?
    /// Why the list of servers is not on disk.
    var mcpSaveError            : String?
    /// The row `mcpDraft` belongs to is open: the edited server's, or the one that adds a server.
    var isMCPEditorOpen         : Bool = false
    var appearanceChoice        : AppearanceChoice = .system
    var selectedTheme           : CoCoTheme = .graphite
    var editorFontFamily        : EditorFontFamily = .sfMono
    var editorFontSize          : Int = 13
    var editorLineSpacing       : LineSpacing = .standard
    var preservesSeededMCP      : Bool = false
    /// Set by Continue on Workspace & Tools: a stage the user has not been through is not completed.
    private(set) var didContinuePastWorkspace = false

    /// Where the pointer was when something other than hovering last set the focus.
    @ObservationIgnored
    private var restingPointer: CGPoint?

    @ObservationIgnored
    private var stateFile: PreservedJSONFile
    private var verificationTask: Task<Void, Never>?

    @ObservationIgnored
    let installAdapter: ACPAdapterInstaller.Install

    init(
        services      : AppServices,
        stateURL      : URL? = CoCoAppSupport.fileURL(named: "onboarding-state.json"),
        installAdapter: @escaping ACPAdapterInstaller.Install = { adapter, version throws(ACPAdapterInstaller.InstallError) in
            try await ACPAdapterInstaller.install(adapter, version: version)
        }
    ) {
        self.services       = services
        self.installAdapter = installAdapter
        var stateFile = PreservedJSONFile(url: stateURL)
        let decoded   = stateFile.read(PersistedState.self)
        self.stateFile = stateFile
        if let decoded {
            self.isCompleted           = decoded.isCompleted || decoded.skipped
            self.defaultPermissionMode = decoded.defaultPermissionMode ?? .askEveryTime
            self.appearanceChoice      = decoded.appearanceChoice ?? .system
            self.selectedTheme         = decoded.selectedTheme ?? .graphite
            self.editorFontFamily      = decoded.editorFontFamily ?? .sfMono
            self.editorFontSize        = min(
                max(decoded.editorFontSize ?? 13, Self.editorFontSizeRange.lowerBound),
                Self.editorFontSizeRange.upperBound
            )
            self.editorLineSpacing     = decoded.editorLineSpacing ?? .standard
            if let savedEndpoints = decoded.apiEndpoints {
                for (raw, url) in savedEndpoints {
                    // An API profile keeps its address itself.
                    if let provider = ModelProvider(rawValue: raw), APIProfileKind(provider: provider) == nil {
                        self.apiEndpoints[provider] = url
                    }
                }
            }
        }
    }

    /// Asks the Keychain which API keys are there. It can take its time to answer, so never on the main thread.
    private func findSavedAPIKeys() async {
        let found = await Task.detached(priority: .userInitiated) {
            ModelProvider.allCases.filter { KeychainSecretStore.hasSecret(forRef: Self.apiKeyRef(for: $0)) }
        }.value
        savedAPIKeyProviders.formUnion(found)
    }

    isolated deinit {
        verificationTask?.cancel()
    }

    static func setupMode(for provider: ModelProvider) -> SetupMode {
        switch provider {
        case .claudeCode, .codex, .antigravity, .openCode, .mistral, .kimi:
            .cli
        case .openAIAPI, .anthropic, .gemini, .openRouter, .customAPI:
            .api
        case .ollama, .cliProxy:
            .localServer
        }
    }

    /// Whether CoCo can chat with it: through its own CLI, or through the API profile of a server. The other API keys
    /// can be saved, but nothing serves them until direct API support arrives (M5).
    static func answersInChats(_ provider: ModelProvider) -> Bool {
        setupMode(for: provider) == .cli || APIProfileKind(provider: provider) != nil
    }

    static func defaultEndpoint(for provider: ModelProvider) -> String {
        switch provider {
        case .openAIAPI:   "https://api.openai.com/v1"
        case .anthropic:   "https://api.anthropic.com/v1"
        case .gemini:      "https://generativelanguage.googleapis.com/v1beta"
        case .mistral:     "https://api.mistral.ai/v1"
        case .kimi:        "https://api.moonshot.ai/v1"
        default:           APIProfileKind(provider: provider)?.suggestedBaseURL ?? ""
        }
    }

    static func apiKeyPortalURL(for provider: ModelProvider) -> URL? {
        switch provider {
        case .openAIAPI:   URL(string: "https://platform.openai.com/api-keys")
        case .anthropic:   URL(string: "https://console.anthropic.com/settings/keys")
        case .gemini:      URL(string: "https://aistudio.google.com/apikey")
        case .openRouter:  URL(string: "https://openrouter.ai/keys")
        case .mistral:     URL(string: "https://console.mistral.ai/api-keys")
        case .kimi:        URL(string: "https://platform.kimi.ai/console/api-keys")
        default:           nil
        }
    }

    nonisolated static func apiKeyRef(for provider: ModelProvider) -> String {
        "coco-provider-key:\(provider.rawValue)"
    }

    /// Providers that satisfy the Agents stage: CoCo can chat with them, and their executable was found on this Mac
    /// or their API profile is set up. Being counted here does not mean verified.
    var readyCount: Int {
        Self.allProviders.filter(isUsable).count
    }

    /// Summary under the welcome title, built only from what is known.
    var headlineText: String {
        let states   = Self.allProviders.map(tileState)
        let verified = states.count { $0 == .verified }
        let found    = states.count { $0 == .found }
        let servers  = states.count { $0 == .unverified }

        var parts: [String] = []
        if verified > 0 {
            parts.append("\(verified) verified")
        }
        if found > 0 {
            parts.append("\(found) agent\(found == 1 ? "" : "s") found on this Mac")
        }
        if servers > 0 {
            parts.append("\(servers) API profile\(servers == 1 ? "" : "s") set up")
        }
        return parts.isEmpty
            ? "Set up an agent now, or continue and do it later."
            : parts.joined(separator: " · ")
    }

    func tileState(for provider: ModelProvider) -> OnboardingTileState {
        switch handshakeByProvider[provider] ?? .idle {
        case .checking:   return .checking
        case .ready:      return Self.answersInChats(provider) ? .verified : .setUp
        case .needsLogin: return .needsLogin
        case .failed:     return .failed
        case .idle:       break
        }
        if let profile = apiProfile(for: provider) {
            return Self.isSetUp(profile) ? .unverified : .notSetUp
        }
        return switch Self.setupMode(for: provider) {
        case .cli:
            switch discoveryByProvider[provider]?.status {
            case .ready:                 .found
            case .inaccessible:          .failed
            case .missing, .unsupported: .notFound
            case nil:                    .pending
            }
        case .api:
            savedAPIKeyProviders.contains(provider) ? .keySaved : .available
        case .localServer:
            .available
        }
    }

    /// One line about a single provider, shown while it is hovered or focused.
    func statusText(for provider: ModelProvider) -> String {
        let detail: String = switch handshakeByProvider[provider] ?? .idle {
        case .needsLogin(let message):
            message
        case .failed(let message):
            ProviderFailure(message).line
        case .idle, .checking, .ready:
            switch tileState(for: provider) {
            case .found:
                discoveryByProvider[provider]?.resolvedPath
                    .map { "Found at \(($0 as NSString).abbreviatingWithTildeInPath)" }
                    ?? OnboardingTileState.found.title
            case .failed:
                "Found, but it can't be run"
            case let state:
                state.title
            }
        }
        return "\(provider.title) · \(detail)"
    }

    private func isUsable(_ provider: ModelProvider) -> Bool {
        guard Self.answersInChats(provider) else { return false }

        return switch handshakeByProvider[provider] ?? .idle {
        case .needsLogin, .failed:     false
        case .idle, .checking, .ready:
            apiProfile(for: provider).map(Self.isSetUp) ?? (discoveryByProvider[provider]?.status == .ready)
        }
    }

    var currentStage: Stage {
        switch phase {
        case .switcher, .detail: .agents
        case .workspace, .mcp:   .workspace
        case .theme:             .appearance
        }
    }

    /// Stages completed in order. A later stage never counts while an earlier one is incomplete;
    /// appearance only completes by pressing Start, which closes onboarding.
    var completedStageCount: Int {
        Self.sequentialPrefix([
            readyCount > 0,
            didContinuePastWorkspace && selectedWorkspaceURL != nil,
            false,
        ])
    }

    /// The single completion rule for every sequential flow: step `N` is done only if `1...N` all are.
    static func sequentialPrefix(_ conditions: [Bool]) -> Int {
        conditions.prefix { $0 }.count
    }

    static func endpointURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil else { return nil }
        return url
    }

    func endpoint(for provider: ModelProvider) -> String {
        if let typed = apiEndpoints[provider] { return typed }

        let saved = apiProfile(for: provider)?.configuration.baseURLString ?? ""
        return saved.isEmpty ? Self.defaultEndpoint(for: provider) : saved
    }

    func setEndpoint(
        _ value     : String,
        for provider: ModelProvider
    ) {
        guard value != endpoint(for: provider) else { return }

        cancelRunningVerification()
        apiEndpoints[provider] = value
        // A verification only holds for the endpoint it ran against.
        handshakeByProvider[provider] = .idle
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceChoice {
        case .system: nil
        case .dark:   .dark
        case .light:  .light
        }
    }

    /// Applies the chosen appearance to the entire macOS app (windows, sheets, menus, toolbars).
    /// Also clears any per-window override so returning from Light/Dark to System always follows
    /// macOS immediately instead of sticking on the previous window appearance.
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

    func saveAPIKey(for provider: ModelProvider) {
        if let profile = apiProfile(for: provider) {
            Task { await save(profile) }
            return
        }
        let trimmed = (apiKeyDrafts[provider] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            handshakeByProvider[provider] = .failed(message: "Enter an API key first.")
            return
        }
        let ref = Self.apiKeyRef(for: provider)
        do {
            try KeychainSecretStore.setSecret(trimmed, forRef: ref)
        } catch {
            handshakeByProvider[provider] = .failed(
                message: "Could not save the API key to the macOS Keychain. \(error.localizedDescription)"
            )
            return
        }
        savedAPIKeyProviders.insert(provider)
        apiKeyDrafts[provider] = ""
        handshakeByProvider[provider] = .idle
    }

    func removeAPIKey(for provider: ModelProvider) {
        cancelRunningVerification()
        if let profile = apiProfile(for: provider) {
            handshakeByProvider[provider] = .idle
            Task { await profile.removeKey() }
            return
        }
        let ref = Self.apiKeyRef(for: provider)
        KeychainSecretStore.deleteSecret(forRef: ref)
        savedAPIKeyProviders.remove(provider)
        handshakeByProvider[provider] = .idle
    }

    func verifyAPISetup(for provider: ModelProvider) {
        let hasKey = savedAPIKeyProviders.contains(provider)
            || !(apiKeyDrafts[provider] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasKey else {
            handshakeByProvider[provider] = .needsLogin(message: "Save an API key to finish setup.")
            return
        }
        if !(apiKeyDrafts[provider] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            saveAPIKey(for: provider)
            // The Keychain said no: that is what there is to say.
            guard handshakeByProvider[provider] == .idle else { return }
        }
        guard Self.endpointURL(endpoint(for: provider)) != nil else {
            handshakeByProvider[provider] = .failed(message: "Endpoint must be a valid http:// or https:// URL.")
            return
        }
        handshakeByProvider[provider] = .ready(agentName: "Key saved, endpoint format valid")
    }

    func refreshDiscovery() async {
        isScanning = true
        defer { isScanning = false }

        // Until then neither the profiles nor the servers are the person's.
        await services.restoration?.value
        await findSavedAPIKeys()
        let current = await services.acpRegistry.allProfiles()
        profiles = current
        let persistedMCP = await services.acpRegistry.currentMCPServers()
        if !preservesSeededMCP || !persistedMCP.isEmpty {
            configuredMCPServers = persistedMCP
        }
        let results = await ProviderDiscoveryService.discover(profiles: current)
        var mapped: [ModelProvider: ProviderDiscoveryResult] = [:]
        for result in results {
            mapped[result.provider] = result
        }
        discoveryByProvider = mapped

        installedACPAdapterPaths = await ACPAdapterInstaller.resolvedAdapterPaths()
    }

    /// Explicitly scans Claude Code (`~/.claude/projects`), Codex (`~/.codex/sessions`), and
    /// standard developer folders (only when the user clicks "Find my projects") without reading
    /// credentials or secrets.
    func findLocalProjects() async {
        isFindingProjects = true
        defer { isFindingProjects = false }

        let found = await Task.detached(priority: .userInitiated) {
            LocalSessionImportService.discover()
        }.value

        discoveredProjects = found
    }

    func selectProvider(_ provider: ModelProvider) {
        focusedProvider = provider
        phase = .detail(provider)
    }

    func goToWorkspace() {
        cancelRunningVerification()
        phase = .workspace
    }

    func goToTheme() {
        cancelRunningVerification()
        didContinuePastWorkspace = true
        phase = .theme
    }

    func goBack() {
        cancelRunningVerification()
        phase = switch phase {
        case .theme, .mcp:                    .workspace
        case .switcher, .detail, .workspace: .switcher
        }
    }

    /// The pointer and the arrow keys move the same focus, and whichever moved last has it: a
    /// pointer that has stayed where it was does not take the focus back.
    func holdFocus(against pointer: CGPoint) {
        restingPointer = pointer
    }

    /// Focuses the provider under the pointer. Returns whether the pointer has the focus.
    func hover(
        _ provider: ModelProvider,
        pointer   : CGPoint
    ) -> Bool {
        guard phase == .switcher, pointer != restingPointer else { return false }

        restingPointer = nil
        if focusedProvider != provider {
            focusedProvider = provider
        }
        return true
    }

    /// Moves along all providers in reading order, wrapping at both ends.
    func moveFocus(by step: Int) {
        let list = Self.allProviders
        guard let index = list.firstIndex(of: focusedProvider) else {
            focusedProvider = list[0]
            return
        }
        focusedProvider = list[(index + step + list.count) % list.count]
    }

    /// Moves to the tile right below or above: both rows have the same columns. Does nothing past the first or last row.
    func moveFocusToRow(below: Bool) {
        let (source, target) = below
            ? (Self.primaryProviders, Self.secondaryProviders)
            : (Self.secondaryProviders, Self.primaryProviders)
        guard let column = source.firstIndex(of: focusedProvider), target.indices.contains(column) else { return }

        focusedProvider = target[column]
    }

    /// Accepts only an existing folder, as a dropped file cannot be a workspace.
    @discardableResult
    func selectWorkspace(_ url: URL) -> Bool {
        guard url.isFileURL,
              (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        else { return false }

        selectedWorkspaceURL = url
        return true
    }

    /// Discovered projects other than the selected one, which is shown on its own above them.
    /// `limit` is how many to list, or `nil` for all of them.
    func listedProjects(limit: Int?) -> [DiscoveredProject] {
        let selectedPath = selectedWorkspaceURL?.standardizedFileURL.path
        let others = discoveredProjects.filter { $0.id != selectedPath }
        return limit.map { Array(others.prefix($0)) } ?? others
    }

    func overrideExecutable(
        _ url       : URL,
        for provider: ModelProvider
    ) async {
        guard var profile = profiles[provider] else { return }

        cancelRunningVerification()
        handshakeByProvider[provider] = .idle
        profile.executable = url.path
        try? await services.acpRegistry.setProfile(profile)
        await refreshDiscovery()
    }

    func verifyConnection(for provider: ModelProvider) {
        if let profile = apiProfile(for: provider) {
            verify(provider) { [weak self] in await self?.check(profile) ?? .idle }
            return
        }
        guard Self.setupMode(for: provider) == .cli else {
            verifyAPISetup(for: provider)
            return
        }

        verify(provider) { [registry = services.acpRegistry] in
            switch await ProviderTest.run(provider, through: registry) {
            case .connected:
                if case .ready(let name, _)? = await registry.states()[provider] { .ready(agentName: name) } else { .ready(agentName: nil) }
            case .signInRequired:      .needsLogin(message: "You need to sign in to \(provider.title).")
            case .failed(let message): .failed(message: message)
            case .checking:            .idle
            }
        }
    }

    /// Runs the one check there can be at a time, and shows what came of it unless it was called off.
    private func verify(
        _ provider: ModelProvider,
        by check  : @escaping () async -> HandshakeState
    ) {
        cancelRunningVerification()
        handshakeByProvider[provider] = .checking
        verificationTask = Task { [weak self] in
            let state = await check()
            guard !Task.isCancelled else { return }

            self?.handshakeByProvider[provider] = state
        }
    }

    /// Stops the running check and clears its state, so no provider is left checking forever.
    func cancelRunningVerification() {
        verificationTask?.cancel()
        verificationTask = nil
        for (provider, state) in handshakeByProvider where state == .checking {
            handshakeByProvider[provider] = .idle
        }
    }

    /// Settings may have changed what this holds since it was last shown: what is written back must be current.
    func syncFromServices() {
        appearanceChoice      = services.appearanceChoice
        selectedTheme         = services.activeTheme
        editorFontFamily      = services.activeEditorFontFamily
        editorFontSize        = services.activeEditorFontSize
        editorLineSpacing     = services.activeEditorLineSpacing
        defaultPermissionMode = services.allowSafeReads ? .allowSafeReads : .askEveryTime
    }

    func applyToServices() {
        services.applyPreferences(
            theme         : selectedTheme,
            fontFamily    : editorFontFamily,
            fontSize      : editorFontSize,
            lineSpacingPts: editorLineSpacing.points,
            allowSafeReads: defaultPermissionMode == .allowSafeReads
        )
        services.appearanceChoice = appearanceChoice
    }

    func complete(skipped: Bool) {
        isCompleted = true

        var rawEndpoints: [String: String] = [:]
        for (provider, value) in apiEndpoints where APIProfileKind(provider: provider) == nil {
            rawEndpoints[provider.rawValue] = value
        }
        // Keep session usable even if state persistence fails.
        try? stateFile.write(
            PersistedState(
                isCompleted          : !skipped,
                skipped              : skipped,
                defaultPermissionMode: defaultPermissionMode,
                appearanceChoice     : appearanceChoice,
                selectedTheme        : selectedTheme,
                apiEndpoints         : rawEndpoints,
                editorFontFamily     : editorFontFamily,
                editorFontSize       : editorFontSize,
                editorLineSpacing    : editorLineSpacing
            )
        )
    }

    /// Each step's own condition, in order. Read them only through `stepProgress(for:)`.
    private func stepConditions(for provider: ModelProvider) -> [Bool] {
        let isVerified: Bool = if case .ready = handshakeByProvider[provider] { true } else { false }
        let hasEndpoint  = hasValidEndpoint(for: provider)
        let hasWorkspace = selectedWorkspaceURL != nil

        return switch Self.setupMode(for: provider) {
        case .cli:
            [discoveryByProvider[provider]?.status == .ready, isVerified, hasWorkspace]
        case .api:
            [hasSavedKey(for: provider), hasEndpoint, isVerified]
        case .localServer:
            [hasEndpoint, isVerified, hasWorkspace]
        }
    }

    func stepProgress(for provider: ModelProvider) -> (completed: Int, total: Int) {
        let conditions = stepConditions(for: provider)
        return (Self.sequentialPrefix(conditions), conditions.count)
    }

    func primaryAction(for provider: ModelProvider) -> OnboardingPrimaryAction {
        Self.primaryAction(
            mode          : Self.setupMode(for: provider),
            completedSteps: stepProgress(for: provider).completed,
            hasKeyDraft   : hasKeyDraft(for: provider),
            isChecking    : handshakeByProvider[provider] == .checking
        )
    }

    /// A CLI or local server is done once verified: its project folder can still be chosen in
    /// Workspace & Tools, so a missing one never blocks leaving the screen.
    static func primaryAction(
        mode          : SetupMode,
        completedSteps: Int,
        hasKeyDraft   : Bool,
        isChecking    : Bool
    ) -> OnboardingPrimaryAction {
        if isChecking { return .verifying }

        switch mode {
        case .cli:
            return switch completedSteps {
            case 0:  .checkAgain
            case 1:  .verify
            default: .done
            }
        case .api:
            if hasKeyDraft || completedSteps == 0 { return .saveKey }
            return completedSteps < 3 ? .verify : .done
        case .localServer:
            return completedSteps < 2 ? .verify : .done
        }
    }

    func isPrimaryActionEnabled(for provider: ModelProvider) -> Bool {
        switch primaryAction(for: provider) {
        case .checkAgain: !isScanning
        case .saveKey:    hasKeyDraft(for: provider) && apiProfile(for: provider)?.isChangingKey != true
        case .verify:     Self.setupMode(for: provider) == .cli || hasValidEndpoint(for: provider)
        case .verifying:  false
        case .done:       true
        }
    }

    func hasValidEndpoint(for provider: ModelProvider) -> Bool {
        endpointProblem(for: provider) == nil
    }

    func hasKeyDraft(for provider: ModelProvider) -> Bool {
        !(apiKeyDrafts[provider] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
#endif
