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

    enum AdapterInstallState: Equatable {
        case idle
        case installing
        case failed(message: String)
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
        .openCode,
        .ollama,
    ]

    static let apiProviders: [ModelProvider] = [
        .gemini,
        .openAIAPI,
        .anthropic,
        .openRouter,
    ]

    /// Every provider on the welcome screen, in keyboard order.
    static let allProviders = primaryProviders + secondaryProviders + apiProviders

    /// Projects listed before "Show All", unless a tall window has room for more.
    static let collapsedProjectLimit = 5

    let services: AppServices

    var phase               : Phase = .switcher
    var focusedProvider     : ModelProvider = .claudeCode
    var profiles            : [ModelProvider: ProviderProfile] = [:]
    var discoveryByProvider : [ModelProvider: ProviderDiscoveryResult] = [:]
    var handshakeByProvider : [ModelProvider: HandshakeState] = [:]
    var adapterStateByProvider: [ModelProvider: AdapterInstallState] = [:]
    var installedACPAdapterPaths: [ModelProvider: String] = [:]
    /// Asks before the adapter offered on the provider's screen is installed.
    var isACPInstallConfirmPresented = false
    var selectedWorkspaceURL: URL?
    var isCompleted         : Bool = false
    var isScanning          : Bool = false

    // API & local server setup state (secrets stay strictly in Keychain).
    var apiKeyDrafts        : [ModelProvider: String] = [:]
    var savedAPIKeyProviders: Set<ModelProvider> = []
    var apiEndpoints        : [ModelProvider: String] = [:]
    var ollamaModels        : [String] = []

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

    init(
        services: AppServices,
        stateURL: URL? = CoCoAppSupport.fileURL(named: "onboarding-state.json")
    ) {
        self.services = services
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
                    if let provider = ModelProvider(rawValue: raw) {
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
        case .openAIAPI, .anthropic, .gemini, .openRouter, .cliProxy, .customAPI:
            .api
        case .ollama:
            .localServer
        }
    }

    /// Whether CoCo can chat with it. API keys and Ollama can be set up, but nothing serves them until direct API
    /// support arrives (M5).
    static func answersInChats(_ provider: ModelProvider) -> Bool {
        setupMode(for: provider) == .cli
    }

    static func defaultEndpoint(for provider: ModelProvider) -> String {
        switch provider {
        case .openAIAPI:   "https://api.openai.com/v1"
        case .anthropic:   "https://api.anthropic.com/v1"
        case .gemini:      "https://generativelanguage.googleapis.com/v1beta"
        case .openRouter:  "https://openrouter.ai/api/v1"
        case .mistral:     "https://api.mistral.ai/v1"
        case .kimi:        "https://api.moonshot.ai/v1"
        case .ollama:      "http://localhost:11434"
        default:           ""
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

    /// Providers that satisfy the Agents stage: CoCo can chat with them and their executable was found on this
    /// Mac. Being counted here does not mean verified.
    var readyCount: Int {
        Self.allProviders.filter(isUsable).count
    }

    /// Summary under the welcome title, built only from what is known.
    var headlineText: String {
        let states   = Self.allProviders.map(tileState)
        let verified = states.count { $0 == .verified }
        let found    = states.count { $0 == .found }
        let keys     = states.count { $0 == .keySaved }

        var parts: [String] = []
        if verified > 0 {
            parts.append("\(verified) verified")
        }
        if found > 0 {
            parts.append("\(found) agent\(found == 1 ? "" : "s") found on this Mac")
        }
        if keys > 0 {
            parts.append("\(keys) API key\(keys == 1 ? "" : "s") saved")
        }
        return parts.isEmpty
            ? "Choose an agent to set it up."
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
        case .needsLogin(let message), .failed(let message):
            message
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
        case .idle, .checking, .ready: discoveryByProvider[provider]?.status == .ready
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
        apiEndpoints[provider] ?? Self.defaultEndpoint(for: provider)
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

        var adapters: [ModelProvider: String] = [:]
        for (provider, recommendation) in ACPAdapterRecommendation.all {
            if let path = ACPAdapterInstaller.resolvedAdapterPath(for: recommendation) {
                adapters[provider] = path
            }
        }
        installedACPAdapterPaths = adapters
    }

    /// The adapter that would connect an installed CLI natively, until the provider is set up on ACP.
    func offeredACPAdapter(for provider: ModelProvider) -> ACPAdapterRecommendation? {
        guard discoveryByProvider[provider]?.status == .ready,
              let profile = profiles[provider], profile.bridge != .acp else { return nil }

        return ACPAdapterRecommendation.recommendation(for: provider)
    }

    func switchToACPAdapter(for provider: ModelProvider) async {
        guard let recommendation = ACPAdapterRecommendation.recommendation(for: provider) else { return }

        // A check still running is about the CLI and says nothing about the adapter.
        cancelRunningVerification()
        do {
            try await services.acpRegistry.setProfile(recommendation.makeACPProfile())
        } catch {
            adapterStateByProvider[provider] = .failed(message: error.localizedDescription)
            return
        }
        adapterStateByProvider[provider] = .idle
        handshakeByProvider[provider] = .idle
        await refreshDiscovery()
    }

    func installAndSwitchToACPAdapter(for provider: ModelProvider) async {
        guard let recommendation = ACPAdapterRecommendation.recommendation(for: provider) else { return }

        adapterStateByProvider[provider] = .installing
        do {
            let installedPath = try await ACPAdapterInstaller.install(recommendation)
            installedACPAdapterPaths[provider] = installedPath
            await switchToACPAdapter(for: provider)
        } catch {
            adapterStateByProvider[provider] = .failed(message: error.localizedDescription)
        }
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

    /// Moves to the nearest tile in the other row. Both rows span the same width, so a tile's
    /// place is its fraction of the row. Does nothing past the first or last row.
    func moveFocusToRow(below: Bool) {
        let rows = [Self.primaryProviders, Self.secondaryProviders, Self.apiProviders]
        guard let rowIndex = rows.firstIndex(where: { $0.contains(focusedProvider) }),
              let index    = rows[rowIndex].firstIndex(of: focusedProvider)
        else { return }

        let targetRowIndex = below ? rowIndex + 1 : rowIndex - 1
        guard rows.indices.contains(targetRowIndex) else { return }

        let source = rows[rowIndex]
        let target = rows[targetRowIndex]
        let fraction = Double(index) / Double(max(1, source.count - 1))
        focusedProvider = target[Int((fraction * Double(max(1, target.count - 1))).rounded())]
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
        switch Self.setupMode(for: provider) {
        case .api:
            verifyAPISetup(for: provider)
            return
        case .localServer:
            verifyLocalOllama()
            return
        case .cli:
            break
        }

        cancelRunningVerification()
        handshakeByProvider[provider] = .checking

        let workspaceURL = selectedWorkspaceURL
        verificationTask = Task { [weak self] in
            guard let self else { return }

            do {
                let client = try await self.services.acpRegistry.connect(provider: provider)
                guard !Task.isCancelled else { return }

                let state = await client.connectionState()
                let agentName: String? = if case .ready(let name, _) = state { name } else { nil }

                if let profile = self.profiles[provider], profile.bridge == .acp,
                   let cwd = workspaceURL?.path {
                    _ = try await client.newSession(
                        cwd       : cwd,
                        mcpServers: []
                    )
                }
                guard !Task.isCancelled else { return }

                self.handshakeByProvider[provider] = .ready(agentName: agentName)
            } catch let error as ProviderError {
                guard !Task.isCancelled else { return }

                if case .rpcError(let code, let message) = error, code == ProviderError.authRequired {
                    self.handshakeByProvider[provider] = .needsLogin(message: message)
                } else if case .signInRequired = error {
                    self.handshakeByProvider[provider] = .needsLogin(message: error.localizedDescription)
                } else {
                    self.handshakeByProvider[provider] = .failed(message: error.localizedDescription)
                }
            } catch {
                guard !Task.isCancelled else { return }

                self.handshakeByProvider[provider] = .failed(message: error.localizedDescription)
            }
        }
    }

    private func verifyLocalOllama() {
        cancelRunningVerification()
        let rawBase = endpoint(for: .ollama).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = Self.endpointURL(rawBase) else {
            handshakeByProvider[.ollama] = .failed(message: "Enter a valid local server URL (e.g. http://localhost:11434).")
            return
        }
        let tagsURL = baseURL.appendingPathComponent("api/tags")
        handshakeByProvider[.ollama] = .checking
        verificationTask = Task { [weak self] in
            guard let self else { return }

            do {
                var request = URLRequest(url: tagsURL)
                request.timeoutInterval = 4
                let (data, _) = try await URLSession.shared.data(for: request)
                guard !Task.isCancelled else { return }

                // Any server can answer on this port; only a model list proves it is Ollama.
                guard let decoded = try? JSONDecoder().decode(OllamaTagsResponse.self, from: data) else {
                    self.handshakeByProvider[.ollama] = .failed(message: "The server at \(rawBase) answered, but it isn't Ollama.")
                    return
                }
                let names = decoded.models.map(\.name)
                self.ollamaModels = names
                self.handshakeByProvider[.ollama] = .ready(
                    agentName: names.isEmpty ? "Ollama reachable (no models pulled yet)" : "\(names.count) local models found"
                )
            } catch {
                guard !Task.isCancelled else { return }

                self.handshakeByProvider[.ollama] = .failed(message: "Ollama is not reachable at \(rawBase). Start it locally and recheck.")
            }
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
        for (provider, value) in apiEndpoints {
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
            [savedAPIKeyProviders.contains(provider), hasEndpoint, isVerified]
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
        case .saveKey:    hasKeyDraft(for: provider)
        case .verify:     Self.setupMode(for: provider) == .cli || hasValidEndpoint(for: provider)
        case .verifying:  false
        case .done:       true
        }
    }

    func hasValidEndpoint(for provider: ModelProvider) -> Bool {
        Self.endpointURL(endpoint(for: provider)) != nil
    }

    private func hasKeyDraft(for provider: ModelProvider) -> Bool {
        !(apiKeyDrafts[provider] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private struct OllamaTagsResponse: Decodable {
        struct Model: Decodable {
            let name: String
        }
        let models: [Model]
    }
}
#endif
