import Foundation

/// Coordinates per-provider `ACPClient` instances, launch profiles, and shared MCP server configs.
actor ACPProviderRegistry {

    let diagnostics: ProviderDiagnosticsStore

    private let profileStore     : ProviderProfileStore?
    private let mcpStore         : MCPServerStore?
    private var profiles         : [ModelProvider: ACPAgentProfile]
    private var overrides        : [ModelProvider: ACPAgentProfile] = [:]
    private var mcpServers       : [MCPServerConfig]
    private var projectMCP       : [UUID: [MCPServerConfig]] = [:]
    private var clients          : [ModelProvider: any ACPClientProtocol] = [:]
    /// Connections being opened, shared by the turns that ask for the same provider meanwhile.
    private var connecting       : [ModelProvider: Task<Result<any ACPClientProtocol, ACPError>, Never>] = [:]
    private var writes           = SerialTasks()
    private let clientFactory    : @Sendable (ACPAgentProfile, (any ACPPermissionHandling)?, ProviderDiagnosticsStore) -> any ACPClientProtocol
    private let permissionHandler: (any ACPPermissionHandling)?

    init(
        profiles         : [ModelProvider: ACPAgentProfile] = ACPAgentProfile.defaultProfiles,
        mcpServers       : [MCPServerConfig] = [],
        permissionHandler: (any ACPPermissionHandling)? = nil,
        diagnostics      : ProviderDiagnosticsStore = ProviderDiagnosticsStore(),
        profileStore     : ProviderProfileStore? = nil,
        mcpStore         : MCPServerStore? = nil,
        clientFactory    : (@Sendable (ACPAgentProfile, (any ACPPermissionHandling)?, ProviderDiagnosticsStore) -> any ACPClientProtocol)? = nil
    ) {
        self.profiles          = profiles
        self.mcpServers        = mcpServers
        self.permissionHandler = permissionHandler
        self.diagnostics       = diagnostics
        self.profileStore      = profileStore
        self.mcpStore          = mcpStore
        #if os(macOS)
        self.clientFactory = clientFactory ?? { profile, handler, diagnostics in
            switch profile.bridge {
            case .acp:
                ACPClient(
                    provider         : profile.provider,
                    transport        : StdioACPTransport(profile: profile),
                    permissionHandler: handler,
                    diagnostics      : diagnostics
                )
            case .claudeCLI:
                ClaudeCLIClient(profile: profile)
            case .codexCLI:
                CodexCLIClient(
                    profile      : profile,
                    contextReader: CodexContextReader(
                        environment: StdioACPTransport.mergedEnvironment(with: profile.environment)
                    )
                )
            }
        }
        #else
        self.clientFactory = clientFactory ?? { profile, handler, diagnostics in
            ACPClient(
                provider         : profile.provider,
                transport        : UnavailableACPTransport(),
                permissionHandler: handler,
                diagnostics      : diagnostics
            )
        }
        #endif
    }

    func loadPersistedState() async {
        if let profileStore {
            let loaded = await profileStore.loadOverrides()
            overrides = loaded
            for (provider, override) in loaded {
                profiles[provider] = override
            }
        }
        if let mcpStore {
            let loaded = await mcpStore.load()
            mcpServers = loaded.global
            projectMCP = loaded.project
        }
    }

    func allProfiles() -> [ModelProvider: ACPAgentProfile] {
        profiles
    }

    func configuredProviders() -> [ModelProvider] {
        ModelProvider.allCases.filter { profiles[$0] != nil }
    }

    func profile(for provider: ModelProvider) -> ACPAgentProfile? {
        profiles[provider]
    }

    func setProfile(_ profile: ACPAgentProfile) async throws(ACPError) {
        let trimmed = profile.executable.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw .notReady("Executable path cannot be empty.")
        }
        var sanitized = profile
        sanitized.executable = trimmed
        profiles[profile.provider] = sanitized
        overrides[profile.provider] = sanitized
        if let profileStore {
            try? await profileStore.saveOverrides(overrides)
        }
        if let existing = clients.removeValue(forKey: profile.provider) {
            await existing.disconnect()
        }
    }

    func resetProfile(for provider: ModelProvider) async {
        if let preset = ACPAgentProfile.defaultProfiles[provider] {
            profiles[provider] = preset
        } else {
            profiles.removeValue(forKey: provider)
        }
        overrides.removeValue(forKey: provider)
        if let profileStore {
            try? await profileStore.saveOverrides(overrides)
        }
        if let existing = clients.removeValue(forKey: provider) {
            await existing.disconnect()
        }
    }

    func currentMCPServers() -> [MCPServerConfig] {
        mcpServers
    }

    func allProjectMCPServers() -> [UUID: [MCPServerConfig]] {
        projectMCP
    }

    func setMCPServers(_ servers: [MCPServerConfig]) {
        mcpServers = servers
        saveMCPServers()
    }

    /// The servers the agent can use, given what it said it supports. Only theirs are the secrets that are read.
    func effectiveMCPServers(
        for provider: ModelProvider,
        projectID   : UUID?,
        capabilities: ACPAgentCapabilities
    ) -> [MCPServerConfig] {
        let bridge = profiles[provider]?.bridge ?? .acp
        return MCPServerResolver.resolve(
            global      : mcpServers,
            project     : projectID.flatMap { projectMCP[$0] } ?? [],
            bridge      : bridge,
            capabilities: capabilities
        )
        .compactMap { entry in
            guard entry.isActive else { return nil }
            return Self.resolvingKeychainSecrets(in: entry.config)
        }
    }

    func setProjectMCPServers(
        _ servers: [MCPServerConfig],
        for projectID: UUID
    ) {
        projectMCP[projectID] = servers
        saveMCPServers()
    }

    private func saveMCPServers() {
        guard let mcpStore else { return }

        writes.add { [mcpServers, projectMCP] in
            try? await mcpStore.save(
                global : mcpServers,
                project: projectMCP
            )
        }
    }

    /// Waits for the saves under way.
    func finishWrites() async {
        await writes.finish()
    }

    private static func resolvingKeychainSecrets(in config: MCPServerConfig) -> MCPServerConfig {
        #if os(macOS)
        var resolved = config
        switch config.transport {
        case .stdio(let command, let args, let env):
            let expandedEnv = env.mapValues { value in
                KeychainSecretStore.isReference(value)
                    ? (KeychainSecretStore.secret(forRef: value) ?? "")
                    : value
            }
            resolved.transport = .stdio(command: command, args: args, env: expandedEnv)
        case .http(let url, let headers):
            let expandedHeaders = headers.mapValues { value in
                KeychainSecretStore.isReference(value)
                    ? (KeychainSecretStore.secret(forRef: value) ?? "")
                    : value
            }
            resolved.transport = .http(url: url, headers: expandedHeaders)
        case .sse(let url, let headers):
            let expandedHeaders = headers.mapValues { value in
                KeychainSecretStore.isReference(value)
                    ? (KeychainSecretStore.secret(forRef: value) ?? "")
                    : value
            }
            resolved.transport = .sse(url: url, headers: expandedHeaders)
        }
        return resolved
        #else
        return config
        #endif
    }

    func client(for provider: ModelProvider) throws(ACPError) -> any ACPClientProtocol {
        if let existing = clients[provider] {
            return existing
        }
        guard let profile = profiles[provider] else {
            throw .unsupportedProvider(provider)
        }
        let created = clientFactory(profile, permissionHandler, diagnostics)
        clients[provider] = created
        return created
    }

    func connect(provider: ModelProvider) async throws(ACPError) -> any ACPClientProtocol {
        if let opening = connecting[provider] {
            return try await opening.value.get()
        }
        let opening = Task { () async -> Result<any ACPClientProtocol, ACPError> in
            do throws(ACPError) {
                return .success(try await openConnection(provider: provider))
            } catch {
                return .failure(error)
            }
        }
        connecting[provider] = opening
        defer { connecting[provider] = nil }
        return try await opening.value.get()
    }

    private func openConnection(provider: ModelProvider) async throws(ACPError) -> any ACPClientProtocol {
        if let existing = clients[provider] {
            let state = await existing.connectionState()
            switch state {
            case .ready:
                return existing
            case .failed, .disconnected:
                clients.removeValue(forKey: provider)
                await existing.disconnect()
            case .starting, .initializing:
                break
            }
        }
        let fresh = try client(for: provider)
        do {
            try await fresh.connect()
            return fresh
        } catch {
            clients.removeValue(forKey: provider)
            await fresh.disconnect()
            throw error
        }
    }

    func disconnect(provider: ModelProvider) async {
        guard let existing = clients.removeValue(forKey: provider) else { return }
        await existing.disconnect()
    }

    func disconnectAll() async {
        let active = clients.values
        clients.removeAll()
        // Side by side: the app may be quitting, and a slow one must not keep the others running.
        await withTaskGroup { group in
            for client in active {
                group.addTask { await client.disconnect() }
            }
        }
    }

    func states() async -> [ModelProvider: ACPConnectionState] {
        var snapshot: [ModelProvider: ACPConnectionState] = [:]
        for (provider, client) in clients {
            snapshot[provider] = await client.connectionState()
        }
        return snapshot
    }
}

#if !os(macOS)
private actor UnavailableACPTransport: ACPTransport {

    let incomingLines: AsyncStream<Data> = AsyncStream { $0.finish() }

    func start() async throws(ACPError) {
        throw .transportFailed("Subprocess stdio transport is only available on macOS.")
    }

    func sendLine(_ data: Data) async throws(ACPError) {
        throw .processNotRunning
    }

    func stop() async {}

    func recentDiagnostics() async -> String {
        "Subprocess stdio transport unavailable on this platform."
    }
}
#endif
