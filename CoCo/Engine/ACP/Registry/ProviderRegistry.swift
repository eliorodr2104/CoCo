import Foundation

/// Coordinates per-provider `ACPClient` instances, launch profiles, and shared MCP server configs.
actor ProviderRegistry {

    let diagnostics: ProviderDiagnosticsStore

    private let profileStore     : ProviderProfileStore?
    private let mcpStore         : MCPServerStore?
    private var profiles         : [ModelProvider: ProviderProfile]
    private var overrides        : [ModelProvider: ProviderProfile] = [:]
    /// The servers of the person's that chats can go to. Their keys are not here: each is read when its tool starts.
    private var apiProfiles      : [APIProfileKind: CLIProxyConfiguration] = [:]
    private var mcpServers       : [MCPServerConfig]
    private var projectMCP       : [UUID: [MCPServerConfig]] = [:]
    private var clients          : [ModelProvider: any ProviderClientProtocol] = [:]
    /// Connections being opened, shared by the turns that ask for the same provider meanwhile.
    private var connecting       : [ModelProvider: Task<Result<any ProviderClientProtocol, ProviderError>, Never>] = [:]
    /// The turns under way, by who answers them. A connection is not closed under them.
    private var turns            : [UUID: ModelProvider] = [:]
    /// What the connections that stay open for their turns were started with, once their profile was changed.
    private var outgoing         : [ModelProvider: ProviderProfile] = [:]
    private var writes           = SerialTasks()
    private let clientFactory    : @Sendable (ProviderProfile, (any ProviderPermissionHandling)?, ProviderDiagnosticsStore) -> any ProviderClientProtocol
    private let permissionHandler: (any ProviderPermissionHandling)?
    /// Reads the secret a Keychain reference stands for.
    private let secret           : @Sendable (String) throws -> String

    init(
        profiles         : [ModelProvider: ProviderProfile] = ProviderProfile.defaultProfiles,
        mcpServers       : [MCPServerConfig] = [],
        permissionHandler: (any ProviderPermissionHandling)? = nil,
        diagnostics      : ProviderDiagnosticsStore = ProviderDiagnosticsStore(),
        profileStore     : ProviderProfileStore? = nil,
        mcpStore         : MCPServerStore? = nil,
        clientFactory    : (@Sendable (ProviderProfile, (any ProviderPermissionHandling)?, ProviderDiagnosticsStore) -> any ProviderClientProtocol)? = nil,
        secret           : (@Sendable (String) throws -> String)? = nil,
        directClient     : CLIProxyClient? = nil,
        onProxyTransition: (@Sendable () async -> Void)? = nil
    ) {
        self.profiles          = profiles
        self.mcpServers        = mcpServers
        self.permissionHandler = permissionHandler
        self.diagnostics       = diagnostics
        self.profileStore      = profileStore
        self.mcpStore          = mcpStore
        #if os(macOS)
        let secret         = secret ?? { try KeychainSecretStore.secret(forRef: $0) }
        self.secret        = secret
        self.clientFactory = clientFactory ?? { profile, handler, diagnostics in
            switch profile.bridge {
            case .acp:
                ACPClient(
                    provider         : profile.provider,
                    transport        : StdioACPTransport(profile: profile),
                    permissionHandler: handler,
                    diagnostics      : diagnostics,
                    steersByPrompting: profile.provider == .antigravity,
                    startingMode     : profile.provider == .claudeCode ? "default" : nil
                )
            case .claudeCLI:
                ClaudeSessionClient(provider: profile.provider, executable: profile.executable, permissionHandler: handler) { arguments, folder in
                    StdioACPTransport(
                        executable : profile.executable,
                        arguments  : profile.arguments + arguments,
                        environment: profile.environment,
                        directory  : folder
                    )
                }
            case .codexCLI:
                CodexAppServerClient(
                    provider         : profile.provider,
                    transport        : StdioACPTransport(
                        executable : profile.executable,
                        arguments  : profile.arguments + ["app-server"],
                        environment: profile.environment
                    ),
                    permissionHandler: handler,
                    modelProvider    : profile.modelProvider
                )
            case .openAICompatible:
                CLIProxyDirectClient(
                    provider                : profile.provider,
                    config                  : profile.directConfig ?? CLIProxyDirectLaunchConfig(),
                    client                  : directClient,
                    diagnostics             : diagnostics,
                    secret                  : { try? secret($0) },
                    onAccountStateTransition: profile.provider == .cliProxy ? onProxyTransition : nil
                )
            }
        }
        #else
        self.secret        = secret ?? { $0 }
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

    func allProfiles() -> [ModelProvider: ProviderProfile] {
        profiles
    }

    func configuredProviders() -> [ModelProvider] {
        ModelProvider.allCases.filter { profiles[$0] != nil }
    }

    func profile(for provider: ModelProvider) -> ProviderProfile? {
        #if os(macOS)
        if let kind = APIProfileKind(provider: provider), let settings = apiProfiles[kind] {
            return settings.agentProfile(of: kind, through: tool(of: settings))
        }
        #endif
        return profiles[provider]
    }

    #if os(macOS)
    /// Applies to the next connection, as `setProfile(_:)` does.
    func setAPIProfile(
        _ settings: CLIProxyConfiguration,
        for kind  : APIProfileKind
    ) async {
        // Those started with the key of CLIProxyAPI, or that are to be, start again too.
        let isExported = kind == .cliProxy && (settings.exportsKeyToCLIs || apiProfiles[kind]?.exportsKeyToCLIs == true)
        let changed    = [kind.provider] + (isExported ? [.codex, .claudeCode] : [])
        let idle       = changed.filter { !keepForTurns($0) }
        apiProfiles[kind] = settings
        for provider in idle {
            await disconnect(provider: provider)
        }
    }

    /// The person's own Claude or Codex, wherever they said it is. One reached through an ACP adapter cannot do it, and
    /// a direct connection needs none.
    private func tool(of settings: CLIProxyConfiguration) -> ProviderProfile? {
        guard !settings.isDirect else { return nil }

        let runner = settings.usedRunner
        let own    = profiles[runner.provider]
        return own?.bridge == runner.bridge ? own : ProviderProfile.defaultProfiles[runner.provider]
    }
    #endif

    /// What the agent is started with, the key of an API profile included: it goes to the client and is not kept.
    private func launchProfile(for provider: ModelProvider) throws(ProviderError) -> ProviderProfile {
        #if os(macOS)
        if let kind = APIProfileKind(provider: provider), let settings = apiProfiles[kind] {
            return try settings.launchProfile(of: kind, through: tool(of: settings), secret: secret)
        }
        #endif
        guard let profile = profiles[provider] else { throw .unsupportedProvider(provider) }
        #if os(macOS)
        return givingProxyKey(to: profile)
        #else
        return profile
        #endif
    }

    #if os(macOS)
    /// Claude and Codex get the key of CLIProxyAPI only where the person asked for it, and never over one of their own.
    private func givingProxyKey(to profile: ProviderProfile) -> ProviderProfile {
        let variable = "CLIPROXY_API_KEY"
        guard profile.provider == .codex || profile.provider == .claudeCode,
              let proxy = apiProfiles[.cliProxy], proxy.exportsKeyToCLIs, let origin = proxy.keyOrigin,
              profile.environment[variable] == nil, ProcessInfo.processInfo.environment[variable] == nil else { return profile }

        var profile = profile
        profile.environment[variable] = try? secret(CLIProxyKeychain.ref(for: origin))
        return profile
    }
    #endif

    /// What the agent that answers now was started with: the profile in use, unless it changed under a turn.
    func connectedProfile(for provider: ModelProvider) -> ProviderProfile? {
        outgoing[provider] ?? profile(for: provider)
    }

    /// Applies to the next connection. Turns under way finish on the one they have.
    func setProfile(_ profile: ProviderProfile) async throws(ProviderError) {
        let trimmed = profile.executable.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw .notReady("Executable path cannot be empty.")
        }
        var sanitized = profile
        sanitized.executable = trimmed
        let isKept = keepForTurns(profile.provider)
        profiles[profile.provider] = sanitized
        overrides[profile.provider] = sanitized
        if let profileStore {
            try? await profileStore.saveOverrides(overrides)
        }
        if !isKept {
            await disconnect(provider: profile.provider)
        }
    }

    /// Before the profile of `provider` changes: whether its connection has turns to finish, and stays for them.
    private func keepForTurns(_ provider: ModelProvider) -> Bool {
        guard clients[provider] != nil, turns.values.contains(provider) else { return false }

        outgoing[provider] = connectedProfile(for: provider)
        return true
    }

    /// The turn has nothing more to ask of its connection.
    func endTurn(_ id: UUID) async {
        guard let provider = turns.removeValue(forKey: id),
              outgoing[provider] != nil,
              !turns.values.contains(provider) else { return }

        await disconnect(provider: provider)
    }

    /// The agent said nobody is signed in, and may only look again when it starts: the next turn starts another one.
    func endSignedOutTurn(_ id: UUID) async {
        guard let provider = turns.removeValue(forKey: id), !turns.values.contains(provider) else { return }

        await disconnect(provider: provider)
    }

    /// Whether a session may be opened before there is anything to ask. With an API profile only when nothing is
    /// left for the person to settle, as a key that was given for another server.
    func canPreopen(_ provider: ModelProvider) -> Bool {
        guard let kind = APIProfileKind(provider: provider) else { return profiles[provider] != nil }
        guard let settings = apiProfiles[kind] else { return false }

        return settings.isInUse && settings.strandedKeyOrigin == nil && (settings.hasUsableKey || !kind.needsKey)
    }

    func resetProfile(for provider: ModelProvider) async {
        let isKept = keepForTurns(provider)
        if let preset = ProviderProfile.defaultProfiles[provider] {
            profiles[provider] = preset
        } else {
            profiles.removeValue(forKey: provider)
        }
        overrides.removeValue(forKey: provider)
        if let profileStore {
            try? await profileStore.saveOverrides(overrides)
        }
        if !isKept {
            await disconnect(provider: provider)
        }
    }

    func currentMCPServers() -> [MCPServerConfig] {
        mcpServers
    }

    func allProjectMCPServers() -> [UUID: [MCPServerConfig]] {
        projectMCP
    }

    /// Throws when they could not be saved: they are in use all the same, until the app quits.
    func setMCPServers(_ servers: [MCPServerConfig]) async throws(PreservedJSONFileError) {
        mcpServers = servers
        try await saveMCPServers()
    }

    /// Changes the servers as they are now, whoever changed them last, so nothing that was added is lost.
    func updateMCPServers(
        _ change: @Sendable (inout [MCPServerConfig]) -> Void
    ) async throws(PreservedJSONFileError) {
        change(&mcpServers)
        try await saveMCPServers()
    }

    /// The servers the agent can use, given what it said it supports. Only theirs are the secrets that are read,
    /// and one that cannot be read is told by the name of its server.
    func effectiveMCPServers(
        for provider: ModelProvider,
        projectID   : UUID?,
        capabilities: ProviderCapabilities
    ) throws(ProviderError) -> [MCPServerConfig] {
        let bridge  = connectedProfile(for: provider)?.bridge ?? .acp
        // A direct connection has no tools: the secrets of theirs are not read for nothing.
        guard bridge != .openAICompatible else { return [] }

        let servers = MCPServerResolver.resolve(
            global      : mcpServers,
            project     : projectID.flatMap { projectMCP[$0] } ?? [],
            bridge      : bridge,
            capabilities: capabilities
        )
        var resolved: [MCPServerConfig] = []
        for server in servers where server.isActive {
            resolved.append(try resolvingSecrets(in: server.config))
        }
        return resolved
    }

    func setProjectMCPServers(
        _ servers: [MCPServerConfig],
        for projectID: UUID
    ) async throws(PreservedJSONFileError) {
        projectMCP[projectID] = servers
        try await saveMCPServers()
    }

    private func saveMCPServers() async throws(PreservedJSONFileError) {
        guard let mcpStore else { return }

        let saved: Result<Void, PreservedJSONFileError> = await withCheckedContinuation { continuation in
            writes.add { [mcpServers, projectMCP] in
                do throws(PreservedJSONFileError) {
                    try await mcpStore.save(
                        global : mcpServers,
                        project: projectMCP
                    )
                    continuation.resume(returning: .success(()))
                } catch {
                    continuation.resume(returning: .failure(error))
                }
            }
        }
        try saved.get()
    }

    /// Waits for the saves under way.
    func finishWrites() async {
        await writes.finish()
    }

    private func resolvingSecrets(in config: MCPServerConfig) throws(ProviderError) -> MCPServerConfig {
        var resolved = config
        resolved.transport = switch config.transport {
        case .stdio(let command, let args, let env):
            .stdio(command: command, args: args, env: try values(env, of: config.name))
        case .http(let url, let headers):
            .http(url: url, headers: try values(headers, of: config.name))
        case .sse(let url, let headers):
            .sse(url: url, headers: try values(headers, of: config.name))
        }
        return resolved
    }

    private func values(
        _ stored : [String: String],
        of server: String
    ) throws(ProviderError) -> [String: String] {
        #if os(macOS)
        var values = stored
        for (field, value) in stored where KeychainSecretStore.isReference(value) {
            do {
                values[field] = try secret(value)
            } catch {
                throw .notReady(
                    "The secret “\(field)” of the MCP server “\(server)” could not be read. \(error.localizedDescription) "
                        + "Add the server again with its secret in Settings → Tools & MCP, or turn it off."
                )
            }
        }
        return values
        #else
        return stored
        #endif
    }

    func client(for provider: ModelProvider) throws(ProviderError) -> any ProviderClientProtocol {
        if let existing = clients[provider] {
            return existing
        }
        let created = clientFactory(try launchProfile(for: provider), permissionHandler, diagnostics)
        clients[provider]  = created
        outgoing[provider] = nil
        return created
    }

    /// The connection to `provider`, opened if need be. The turn that asks for it keeps it until `endTurn(_:)`.
    func connect(
        provider  : ModelProvider,
        for turnID: UUID? = nil
    ) async throws(ProviderError) -> any ProviderClientProtocol {
        // A new turn may join the earlier connection, but not when that one leads to a server the person has left.
        if turnID != nil, APIProfileKind(provider: provider) != nil {
            // The turn before it can be over and not have let go of it yet.
            for _ in 0..<20 where outgoing[provider] != nil { try? await Task.sleep(for: .milliseconds(50)) }
        }
        if outgoing[provider] != nil, turnID == nil || APIProfileKind(provider: provider) != nil {
            throw .notReady("\(provider.title) is still answering with its earlier settings. Try again once it is done.")
        }
        if let turnID { turns[turnID] = provider }
        if let opening = connecting[provider] {
            return try await opening.value.get()
        }
        let opening = Task { () async -> Result<any ProviderClientProtocol, ProviderError> in
            do throws(ProviderError) {
                return .success(try await openConnection(provider: provider))
            } catch {
                return .failure(error)
            }
        }
        connecting[provider] = opening
        defer { connecting[provider] = nil }
        return try await opening.value.get()
    }

    private func openConnection(provider: ModelProvider) async throws(ProviderError) -> any ProviderClientProtocol {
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

    /// The models the agent offers and the one it begins with, asked of one that is started for this alone and ended
    /// again: the connection of the chats stays as it is, and nothing is asked of a model.
    func listModels(
        of provider : ModelProvider,
        within limit: Duration = .seconds(20)
    ) async throws(ProviderError) -> ProviderSessionOptions {
        let profile  = try launchProfile(for: provider)
        let client   = clientFactory(profile, nil, diagnostics)
        let deadline = Task {
            try await Task.sleep(for: limit)
            await client.disconnect()
        }
        let listed = await Self.options(of: client, bridge: profile.bridge)
        deadline.cancel()
        // It may take its time to go, which the list does not wait for.
        Task { await client.disconnect() }
        // Nobody but the deadline cuts it off.
        if case .failure(.cancelled) = listed { throw .timeout(method: "model list") }
        return try listed.get()
    }

    private static func options(
        of client: any ProviderClientProtocol,
        bridge   : ProviderProfile.BridgeKind
    ) async -> Result<ProviderSessionOptions, ProviderError> {
        do throws(ProviderError) {
            try await client.connect()
            // Codex tells them as it connects, the others once a session is opened.
            let session = bridge == .codexCLI ? "" : try await client.newSession(
                cwd       : FileManager.default.temporaryDirectory.path(percentEncoded: false),
                mcpServers: []
            )
            return .success(await client.sessionOptions(sessionID: session))
        } catch {
            return .failure(error)
        }
    }

    func disconnect(provider: ModelProvider) async {
        outgoing[provider] = nil
        guard let existing = clients.removeValue(forKey: provider) else { return }
        await existing.disconnect()
    }

    func disconnectAll() async {
        let active = clients.values
        clients.removeAll()
        outgoing.removeAll()
        // Side by side: the app may be quitting, and a slow one must not keep the others running.
        await withTaskGroup { group in
            for client in active {
                group.addTask { await client.disconnect() }
            }
        }
    }

    func states() async -> [ModelProvider: ProviderConnectionState] {
        var snapshot: [ModelProvider: ProviderConnectionState] = [:]
        for (provider, client) in clients {
            snapshot[provider] = await client.connectionState()
        }
        return snapshot
    }
}

#if !os(macOS)
private actor UnavailableACPTransport: ACPTransport {

    let incomingLines: AsyncStream<Data> = AsyncStream { $0.finish() }

    func start() async throws(ProviderError) {
        throw .transportFailed("Subprocess stdio transport is only available on macOS.")
    }

    func sendLine(_ data: Data) async throws(ProviderError) {
        throw .processNotRunning
    }

    func stop() async {}

    func recentDiagnostics() async -> String {
        "Subprocess stdio transport unavailable on this platform."
    }
}
#endif
