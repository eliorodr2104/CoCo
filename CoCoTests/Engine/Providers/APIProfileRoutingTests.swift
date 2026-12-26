#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// From a saved profile to the tool that is started for it. The tools are scripts that write down what they were
/// given, the Keychain is made up, and nothing is sent to any server.
@MainActor
final class APIProfileRoutingTests {

    private typealias Client = ConversationTurnIsolationTests.ScriptedFakeProviderClient

    private nonisolated static let key    = "sk-route-51c7"
    private nonisolated static let origin = "https://first.test:443"

    private let folder = FileManager.default.temporaryDirectory.appending(path: "coco-routing-\(UUID().uuidString)")

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func settings(
        _ runner : APIRunner,
        address  : String = "https://first.test/v1",
        keyOrigin: String? = origin
    ) -> CLIProxyConfiguration {
        CLIProxyConfiguration(isEnabled: true, baseURLString: address, keyOrigin: keyOrigin, runner: runner)
    }

    /// A tool that answers as `runner` does, and keeps its environment, arguments and input beside itself.
    private func tool(_ runner: APIRunner) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let answer = switch runner {
        case .claude:
            #"""
            id=$(printf '%s' "$line" | sed -n 's/.*"request_id":"\([^"]*\)".*/\1/p')
            printf '{"type":"control_response","response":{"request_id":"%s","subtype":"success","response":{}}}\n' "$id"
            """#
        case .codex:
            #"""
            id=$(printf '%s' "$line" | sed -n 's/.*"id":\([0-9]*\).*/\1/p')
            [ -n "$id" ] && printf '{"id":%s,"result":{"thread":{"id":"t"}}}\n' "$id"
            """#
        case .direct:
            ""
        }
        let script = """
        #!/bin/sh
        env > "$0.env"
        printf '%s\\n' "$@" > "$0.args"
        while read -r line; do
        printf '%s\\n' "$line" >> "$0.input"
        \(answer)
        done
        """
        let url = folder.appending(path: runner.rawValue)
        try Data(script.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return url
    }

    private func written(_ part: String, by tool: URL) throws -> [String] {
        try String(contentsOf: tool.appendingPathExtension(part), encoding: .utf8).split(separator: "\n").map(String.init)
    }

    /// The registry as the app makes it, with `tool` in the place of the person's own Claude or Codex.
    private func registry(
        _ runner   : APIRunner,
        tool       : URL,
        environment: [String: String] = [:],
        secret     : @escaping @Sendable (String) throws -> String
    ) -> ProviderRegistry {
        let own = ProviderProfile(provider: runner.provider, bridge: runner.bridge, executable: tool.path, environment: environment)
        return ProviderRegistry(profiles: [runner.provider: own], secret: secret)
    }

    // MARK: - Claude

    @Test("Claude gets the server and the key in its environment only, over whatever else would lead elsewhere")
    func claude() async throws {
        let tool     = try tool(.claude)
        let asked    = Mutex<[String]>([])
        let registry = registry(.claude, tool: tool, environment: ["ANTHROPIC_API_KEY": "sk-own", "ANTHROPIC_BASE_URL": "https://own.test", "MINE": "1"]) { ref in
            asked.withLock { $0.append(ref) }
            return Self.key
        }
        await registry.setAPIProfile(settings(.claude), for: .openRouter)
        // Setting it up reads no key.
        #expect(asked.withLock { $0.isEmpty })

        let client = try await registry.connect(provider: .openRouter, for: UUID())
        #expect(client is ClaudeSessionClient && client.provider == .openRouter)
        _ = try await client.newSession(cwd: folder.path, mcpServers: [])
        await registry.disconnectAll()

        let environment = try written("env", by: tool)
        #expect(environment.contains("ANTHROPIC_BASE_URL=https://first.test"))
        #expect(environment.contains("ANTHROPIC_AUTH_TOKEN=\(Self.key)"))
        #expect(environment.contains("CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST=1"))
        #expect(environment.contains("ANTHROPIC_API_KEY=") && environment.contains("MINE=1"))
        #expect(!environment.joined().contains("sk-own"))
        for part in ["args", "input"] {
            #expect(try !written(part, by: tool).joined().contains(Self.key), "\(part)")
        }
        #expect(asked.withLock { $0 } == [CLIProxyKeychain.ref(for: Self.origin, scope: APIProfileKind.openRouter.keychainScope)])
    }

    @Test("Without a key Claude is given a word in its place, so that it does not send the person's own login")
    func claudeWithoutKey() async throws {
        let profile = try settings(.claude, address: "http://localhost:11434", keyOrigin: nil).launchProfile(
            of     : .ollama,
            through: ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "claude"),
            secret : { _ in throw KeychainSecretError.missing }
        )
        #expect(profile.environment["ANTHROPIC_BASE_URL"] == "http://localhost:11434")
        #expect(profile.environment["ANTHROPIC_AUTH_TOKEN"] == "no-key")
    }

    // MARK: - Codex

    @Test("Codex gets the server with each thread, beside the MCP servers, and the key in its environment only")
    func codex() async throws {
        let tool     = try tool(.codex)
        let registry = registry(.codex, tool: tool) { _ in Self.key }
        await registry.setAPIProfile(settings(.codex), for: .custom)

        let client = try await registry.connect(provider: .customAPI, for: UUID())
        #expect(client is CodexAppServerClient && client.provider == .customAPI)
        let server = MCPServerConfig(name: "db", transport: .stdio(command: "mcp", args: [], env: [:]))
        _ = try await client.newSession(cwd: folder.path, mcpServers: [server])
        _ = try await client.openSession(cwd: folder.path, mcpServers: [server], from: .resume("old"))
        await registry.disconnectAll()

        #expect(try written("env", by: tool).contains("\(CodexModelProvider.keyVariable)=\(Self.key)"))
        #expect(try written("args", by: tool) == ["app-server"])
        let input = try written("input", by: tool)
        #expect(!input.joined().contains(Self.key))

        let messages = try input.map { try JSONDecoder().decode(JSONValue.self, from: Data($0.utf8)) }
        for method in ["thread/start", "thread/resume"] {
            let params = messages.first { $0["method"]?.stringValue == method }?["params"]
            #expect(params?["modelProvider"]?.stringValue == "coco_proxy", "\(method)")
            #expect(params?["config"]?["mcp_servers"]?["db"]?["command"]?.stringValue == "mcp", "\(method)")
            #expect(params?["config"]?["model_providers"] == .object(["coco_proxy": .object([
                "name"    : .string("Custom API"),
                "base_url": .string("https://first.test/v1"),
                "wire_api": .string("responses"),
                "env_key" : .string(CodexModelProvider.keyVariable),
            ])]), "\(method)")
        }
    }

    @Test("Codex is told of no variable when there is no key, and of no server when it is the person's own")
    func codexWithoutKey() async throws {
        let profile = try settings(.codex, address: "http://localhost:11434", keyOrigin: nil).launchProfile(
            of     : .ollama,
            through: ProviderProfile(provider: .codex, bridge: .codexCLI, executable: "codex"),
            secret : { _ in throw KeychainSecretError.missing }
        )
        #expect(profile.modelProvider?.json["env_key"] == nil)
        #expect(profile.environment[CodexModelProvider.keyVariable] == nil)

        let transport = ScriptedACPTransport { message, transport in
            guard let id = message["id"]?.intValue else { return }
            await transport.emitRaw(Data(#"{"id":\#(id),"result":{"thread":{"id":"t"}}}"#.utf8))
        }
        let own = CodexAppServerClient(transport: transport)
        try await own.connect()
        _ = try await own.newSession(cwd: "/tmp", mcpServers: [])
        let params = await transport.sentMessages().first { $0["method"]?.stringValue == "thread/start" }?["params"]
        #expect(params?["config"]?["mcp_servers"] != nil)
        #expect(params?["modelProvider"] == nil && params?["config"]?["model_providers"] == nil)
        await own.disconnect()
    }

    // MARK: - Direct API

    @Test("Direct API connects without spawning a local tool and routes via CLIProxyDirectClient")
    func direct() async throws {
        let server = StubServer { request in
            if request.url?.path == "/v1/chat/completions" {
                let body = """
                {"id":"chatcmpl-1","model":"gpt-4.1","choices":[{"index":0,"message":{"role":"assistant","content":"hi"},"finish_reason":"stop"}],"usage":{"prompt_tokens":5,"completion_tokens":2}}
                """
                return .answer(headers: ["Content-Type": "application/json"], body: Data(body.utf8))
            }
            return .answer(body: StubServer.list(["gpt-4.1"]))
        }
        let origin = server.address + ":443"
        let registry = ProviderRegistry(
            secret          : { _ in Self.key },
            directHTTPClient: StubServer.client()
        )
        var config = settings(.direct, address: server.address + "/v1", keyOrigin: origin)
        config.prefersStreaming = false
        await registry.setAPIProfile(config, for: .cliProxy)

        let client = try await registry.connect(provider: .cliProxy, for: UUID())
        #expect(client is CLIProxyDirectClient && client.provider == .cliProxy)
        #expect(await registry.profile(for: .cliProxy)?.bridge == .openAICompatible)
        #expect(await registry.profile(for: .cliProxy)?.directConfig == nil)
        #expect(await registry.profile(for: .cliProxy)?.environment.isEmpty == true)

        let sessionID = try await client.newSession(cwd: folder.path, mcpServers: [])
        try await client.configureSession(
            sessionID: sessionID,
            selection: ModelSelection(provider: .cliProxy, model: "gpt-4.1")
        )
        let stopReason = try await client.prompt(sessionID: sessionID, blocks: [.text("hello")])
        #expect(stopReason == "end_turn")
        let chatRequest = try #require(server.requests.first { $0.url?.path == "/v1/chat/completions" })
        #expect(chatRequest.httpMethod == "POST")
        #expect(chatRequest.value(forHTTPHeaderField: "Authorization") == "Bearer \(Self.key)")
        await registry.disconnectAll()
    }

    // MARK: - What is refused

    @Test("Nothing is started and no key is read for a server that may not have it", arguments: [
        // The key is another server's, or this one's at another port.
        CLIProxyConfiguration(isEnabled: true, baseURLString: "https://second.test", keyOrigin: origin),
        CLIProxyConfiguration(isEnabled: true, baseURLString: "https://first.test:8443", keyOrigin: origin),
        // Off, without an address, or with one written into the file by hand.
        CLIProxyConfiguration(isEnabled: false, baseURLString: "https://first.test", keyOrigin: origin),
        CLIProxyConfiguration(isEnabled: true, keyOrigin: origin),
        CLIProxyConfiguration(isEnabled: true, baseURLString: "http://first.test", keyOrigin: "http://first.test:80"),
        CLIProxyConfiguration(isEnabled: true, baseURLString: "https://me:pw@first.test", keyOrigin: origin),
        CLIProxyConfiguration(isEnabled: true, baseURLString: "https://first.test/?a=b", keyOrigin: origin),
        CLIProxyConfiguration(isEnabled: true, baseURLString: "https://first.test/#a", keyOrigin: origin),
    ])
    func refused(settings: CLIProxyConfiguration) async throws {
        let isStarted = Mutex(false)
        let isAsked   = Mutex(false)
        for runner in APIRunner.allCases {
            var settings = settings
            settings.runner = runner
            let registry = ProviderRegistry(
                clientFactory: { profile, _, _ in
                    isStarted.withLock { $0 = true }
                    return Client(provider: profile.provider)
                },
                secret: { _ in
                    isAsked.withLock { $0 = true }
                    return Self.key
                }
            )
            await registry.setAPIProfile(settings, for: .custom)
            let error = await #expect(throws: ProviderError.self) { try await registry.connect(provider: .customAPI, for: UUID()) }
            guard case .notReady(let words) = error else {
                Issue.record("Not said in words: \(String(describing: error))")
                return
            }
            #expect(words.contains("Settings") || words.contains("address"))
            #expect(!words.contains("pw"))
        }
        #expect(!isStarted.withLock { $0 } && !isAsked.withLock { $0 })
    }

    @Test("A key that cannot be read stops the chat instead of going without it")
    func unreadableKey() async throws {
        let registry = ProviderRegistry(
            clientFactory: { profile, _, _ in Client(provider: profile.provider) },
            secret       : { _ in throw KeychainSecretError.missing }
        )
        await registry.setAPIProfile(settings(.claude), for: .custom)
        await #expect(throws: ProviderError.self) { try await registry.connect(provider: .customAPI, for: UUID()) }
    }

    // MARK: - Changes

    @Test("What the registry shows of a profile has no key, and the next connection is made with the new settings")
    func changes() async throws {
        let given    = Mutex<[ProviderProfile]>([])
        let registry = ProviderRegistry(
            clientFactory: { profile, _, _ in
                given.withLock { $0.append(profile) }
                return Client(provider: profile.provider)
            },
            secret: { $0 }
        )
        await registry.setAPIProfile(settings(.claude), for: .custom)
        let turn  = UUID()
        let first = try await registry.connect(provider: .customAPI, for: turn)
        #expect(await registry.profile(for: .customAPI)?.environment.isEmpty == true)
        #expect(await registry.connectedProfile(for: .customAPI)?.bridge == .claudeCLI)

        // The turn under way finishes where it began; one that asks meanwhile does not follow it there.
        await registry.setAPIProfile(settings(.codex, address: "https://second.test", keyOrigin: "https://second.test:443"), for: .custom)
        #expect(await first.connectionState().isReady)
        #expect(await registry.connectedProfile(for: .customAPI)?.bridge == .claudeCLI)
        await #expect(throws: ProviderError.self) { try await registry.connect(provider: .customAPI, for: UUID()) }

        // One sent as the turn ends waits for it to let go.
        let next = Task { try await registry.connect(provider: .customAPI, for: UUID()) }
        try await Task.sleep(for: .milliseconds(20))
        await registry.endTurn(turn)
        #expect(try await next.value as AnyObject !== first as AnyObject)
        #expect(await !first.connectionState().isReady)
        #expect(given.withLock { $0.map(\.bridge) } == [.claudeCLI, .codexCLI])
        #expect(given.withLock { $0.last?.modelProvider?.baseURL.absoluteString } == "https://second.test/v1")
    }

    @Test("A profile changed in Settings is the one chats use, and launching asks neither the server nor the Keychain")
    func followsTheStore() async throws {
        let reads    = Mutex(0)
        let given    = Mutex<[ProviderProfile]>([])
        let server   = StubServer(models: ["m-2", "m-1"])
        let keychain = FakeKeychain()
        let registry = ProviderRegistry(
            clientFactory: { profile, _, _ in
                given.withLock { $0.append(profile) }
                return Client(provider: profile.provider)
            },
            secret: { ref in
                reads.withLock { $0 += 1 }
                return try keychain.keychain.read(ref)
            }
        )
        try await CLIProxyConfigurationFile(fileURL: folder.appending(path: "api-profile-ollama.json"))
            .save(CLIProxyConfiguration(isEnabled: true, baseURLString: server.address, keyOrigin: server.address + ":443"))
        let services = AppServices(
            permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
            acpRegistry      : registry,
            preferencesStore : PreferencesStore(fileURL: nil),
            shortcutStore    : ShortcutBindingsStore(fileURL: nil),
            conversationStore: DurableConversationStore(storageURL: nil),
            usageLedger      : UsageLedger(fileURL: nil),
            importedUsage    : UsageLedger(fileURL: nil),
            attachmentStore  : AttachmentStore(folder: folder.appending(path: "Attachments")),
            cliProxy         : CLIProxyStore(
                file    : CLIProxyConfigurationFile(fileURL: folder.appending(path: "cli-proxy.json")),
                keychain: keychain.keychain,
                client  : StubServer.client()
            ),
            stateURL         : nil
        )
        await services.restoration?.value
        #expect(services.apiProfiles.map(\.kind) == APIProfileKind.allCases)
        #expect(await registry.profile(for: .ollama) != nil)
        #expect(server.requests.isEmpty && reads.withLock { $0 } == 0)

        let store = try #require(services.apiProfiles.first { $0.kind == .ollama })
        #expect(await store.saveKey(Self.key))
        _ = try await registry.connect(provider: .ollama)
        #expect(given.withLock { $0.last?.environment["ANTHROPIC_AUTH_TOKEN"] } == Self.key)

        // A test finds the models and leaves the tools alone; another key is for the next connection.
        let client = try await registry.connect(provider: .ollama)
        await store.probe()
        await services.finishWrites()
        #expect(store.configuration.offeredModels.map(\.id) == ["m-1", "m-2"])
        #expect(await client.connectionState().isReady)
        #expect(await store.saveKey("sk-next"))
        #expect(await !client.connectionState().isReady)
        _ = try await registry.connect(provider: .ollama)
        #expect(given.withLock { $0.last?.environment["ANTHROPIC_AUTH_TOKEN"] } == "sk-next")

        // Another server has other models, and does not get the key.
        try store.setBaseURL("https://second.test")
        await services.finishWrites()
        #expect(store.configuration.modelIDs == nil)
        await #expect(throws: ProviderError.self) { try await registry.connect(provider: .ollama) }

        // Each profile has its own keys: this one's is not the proxy's.
        #expect(keychain.contents.keys.allSatisfy { $0.contains("api-ollama") })
        await registry.disconnectAll()
    }

    @Test("The model picker offers the profiles in use with their servers' models, and not the others")
    func offered() async throws {
        let model = ShellModel(services: .makePreviewServices())
        await model.services.restoration?.value
        model.offerAPIProfiles()
        #expect(model.conversation.composer.offeredProviders.allSatisfy { APIProfileKind(provider: $0) == nil })

        let store = try #require(model.services.apiProfiles.first { $0.kind == .ollama })
        try store.setBaseURL("http://localhost:11434")
        store.setEnabled(true)
        model.offerAPIProfiles()
        #expect(model.conversation.composer.offeredProviders.filter { APIProfileKind(provider: $0) != nil } == [.ollama])
        // Not tested yet, so no name is made up.
        #expect(model.conversation.composer.catalogues[.ollama]?.map(\.id) == [""])
    }

    @Test("Changing CLIProxyAPI disconnects idle built-in clients but keeps an active turn")
    func cliProxyChangeKeepsActiveTurn() async throws {
        let codex = Client(provider: .codex)
        let claude = Client(provider: .claudeCode)
        let registry = ProviderRegistry(
            profiles: [
                .codex: ProviderProfile(provider: .codex, bridge: .codexCLI, executable: "codex"),
                .claudeCode: ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "claude"),
            ],
            clientFactory: { profile, _, _ in profile.provider == .codex ? codex : claude }
        )
        let activeTurn = UUID()
        _ = try await registry.connect(provider: .codex, for: activeTurn)
        _ = try await registry.connect(provider: .claudeCode)
        await registry.setAPIProfile(settings(.direct, address: "http://localhost:11434", keyOrigin: nil), for: .cliProxy)
        #expect(await codex.connectionState().isReady)
        #expect(await claude.connectionState() == .disconnected)
        await registry.endTurn(activeTurn)
        #expect(await codex.connectionState() == .disconnected)
    }

    @Test("Connect-time discovery is supported by Codex CLI and OpenAI-compatible bridges only")
    func connectTimeDiscoveryBridges() async {
        let registry = ProviderRegistry(profiles: [
            .codex: ProviderProfile(provider: .codex, bridge: .codexCLI, executable: "codex"),
            .customAPI: ProviderProfile(provider: .customAPI, bridge: .openAICompatible, executable: "direct"),
            .claudeCode: ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "claude"),
            .antigravity: ProviderProfile(provider: .antigravity, bridge: .acp, executable: "acp"),
        ])
        let codex = await registry.supportsConnectTimeModelDiscovery(for: .codex)
        let custom = await registry.supportsConnectTimeModelDiscovery(for: .customAPI)
        let claude = await registry.supportsConnectTimeModelDiscovery(for: .claudeCode)
        let antigravity = await registry.supportsConnectTimeModelDiscovery(for: .antigravity)
        #expect(codex)
        #expect(custom)
        #expect(!claude)
        #expect(!antigravity)
    }

    @Test("CLIProxyAPI injects CLIPROXY_API_KEY transiently into built-in Codex only when exportEnvKeyToCLIs is enabled")
    func codexEnvExport() async throws {
        let tool = try tool(.codex)
        let registry = registry(.codex, tool: tool) { _ in Self.key }
        var proxy = settings(.direct, address: "https://first.test", keyOrigin: Self.origin)
        proxy.exportEnvKeyToCLIs = true
        await registry.setAPIProfile(proxy, for: .cliProxy)

        let client = try await registry.connect(provider: .codex, for: UUID())
        #expect(await registry.profile(for: .codex)?.environment["CLIPROXY_API_KEY"] == nil)
        _ = try await client.newSession(cwd: folder.path, mcpServers: [])
        await registry.disconnectAll()
        #expect(try written("env", by: tool).contains("CLIPROXY_API_KEY=\(Self.key)"))

        // Turning exportEnvKeyToCLIs off stops injecting the key.
        let toolOff = folder.appending(path: "codex-off")
        try FileManager.default.copyItem(at: tool, to: toolOff)
        let registryOff = self.registry(.codex, tool: toolOff) { _ in Self.key }
        proxy.exportEnvKeyToCLIs = false
        await registryOff.setAPIProfile(proxy, for: .cliProxy)
        let clientOff = try await registryOff.connect(provider: .codex, for: UUID())
        _ = try await clientOff.newSession(cwd: folder.path, mcpServers: [])
        await registryOff.disconnectAll()
        #expect(try !written("env", by: toolOff).contains("CLIPROXY_API_KEY=\(Self.key)"))
    }

    @Test("showInModelPicker hides CLIProxyAPI while isInUse stays true, and offerAPIProfiles upgrades empty model selection")
    func pickerVisibilityAndUpgrade() async throws {
        let server = StubServer(models: ["gpt-5-mini", "gpt-5"])
        let keychain = FakeKeychain()
        let services = AppServices(
            permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
            profileStore     : ProviderProfileStore(fileURL: nil),
            mcpStore         : MCPServerStore(fileURL: nil),
            preferencesStore : PreferencesStore(fileURL: nil),
            shortcutStore    : ShortcutBindingsStore(fileURL: nil),
            conversationStore: DurableConversationStore(storageURL: nil),
            usageLedger      : UsageLedger(fileURL: nil),
            importedUsage    : UsageLedger(fileURL: nil),
            attachmentStore  : AttachmentStore(folder: folder.appending(path: "Attachments-upgrade")),
            cliProxy         : CLIProxyStore(
                file    : CLIProxyConfigurationFile(fileURL: folder.appending(path: "upgrade.json")),
                keychain: keychain.keychain,
                client  : StubServer.client()
            ),
            stateURL         : nil
        )
        let model = ShellModel(services: services)
        await model.services.restoration?.value
        let store = try #require(model.services.apiProfiles.first { $0.kind == .cliProxy })
        try store.setBaseURL(server.address)
        store.setEnabled(true)
        store.setShowInModelPicker(false)
        #expect(store.configuration.isInUse)
        #expect(!store.configuration.isOfferedInPicker)
        model.offerAPIProfiles()
        #expect(!model.conversation.composer.offeredProviders.contains(.cliProxy))

        store.setShowInModelPicker(true)
        model.conversation.composer.selectModel(ModelSelection(provider: .cliProxy, model: ""))
        await store.probe()
        model.offerAPIProfiles()
        #expect(model.conversation.composer.offeredProviders.contains(.cliProxy))
        #expect(model.conversation.composer.modelSelection.model == "gpt-5")
    }
}
#endif
