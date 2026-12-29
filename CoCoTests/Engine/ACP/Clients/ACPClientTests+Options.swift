import Foundation
import Testing
@testable import CoCo

/// What the person chose reaches the session under the agent's own names, and what is said first leaves first.
extension ACPClientTests {

    /// Connects to an agent whose `session/new` answers with `session`, and opens one. Every other request gets `{}`,
    /// but a prompt, which stays without an answer.
    private func open(
        _ session   : [String: JSONValue],
        provider    : ModelProvider = .claudeCode,
        startingMode: String? = nil,
        diagnostics : ProviderDiagnosticsStore? = nil
    ) async throws -> (client: ACPClient, transport: ScriptedACPTransport) {
        let transport = ScriptedACPTransport { message, transport in
            guard let id = message["id"], let method = message["method"]?.stringValue, method != "session/prompt" else { return }
            let result: JSONValue = switch method {
            case "initialize":  .object(["protocolVersion": .number(1)])
            case "session/new": .object(session.merging(["sessionId": .string("s")]) { $1 })
            default:            .object([:])
            }
            try? await transport.emitJSON(.object(["jsonrpc": .string("2.0"), "id": id, "result": result]))
        }
        let client = ACPClient(provider: provider, transport: transport, diagnostics: diagnostics, startingMode: startingMode)
        try await client.connect()
        _ = try await client.newSession(cwd: "/tmp", mcpServers: [])
        return (client, transport)
    }

    /// What was asked for after the session was there, each as its method and the choice in it.
    private func asked(of transport: ScriptedACPTransport) async -> [[String?]] {
        await transport.sentMessages().dropFirst(2).map { message in
            let params = message["params"]
            return [message["method"]?.stringValue, params?["configId"]?.stringValue, (params?["value"] ?? params?["modelId"] ?? params?["modeId"])?.stringValue]
        }
    }

    private func choice(_ id: String, _ category: String, now: String, of values: [String]) -> JSONValue {
        .object([
            "id": .string(id), "category": .string(category), "type": .string("select"), "currentValue": .string(now),
            "options": .array(values.map { .object(["value": .string($0), "name": .string($0)]) }),
        ])
    }

    @Test("The model and the effort are set by the names the agent gives them, and only when they change")
    func setsOptionsByTheAgentsNames() async throws {
        let (client, transport) = try await open(["configOptions": .array([
            choice("the-model", "model", now: "big", of: ["big", "small"]),
            choice("the-effort", "thought_level", now: "medium", of: ["low", "medium"]),
        ])])
        try await client.configureSession(sessionID: "s", selection: ModelSelection(provider: .claudeCode, model: "big", effort: .medium))
        #expect(await asked(of: transport).isEmpty)

        try await client.configureSession(sessionID: "s", selection: ModelSelection(provider: .claudeCode, model: "small", effort: .low))
        #expect(await asked(of: transport) == [
            ["session/set_config_option", "the-model", "small"],
            ["session/set_config_option", "the-effort", "low"],
        ])
    }

    @Test("An older agent takes the model alone, and one that offers no choice is asked for nothing")
    func setsWhatThereIsToSet() async throws {
        let small = ModelSelection(provider: .claudeCode, model: "small", effort: .low)
        let older = try await open(["models": .object([
            "currentModelId" : .string("big"),
            "availableModels": .array(["big", "small"].map { .object(["modelId": .string($0), "name": .string($0)]) }),
        ])])
        try await older.client.configureSession(sessionID: "s", selection: small)
        #expect(await asked(of: older.transport) == [["session/set_model", nil, "small"]])

        let silent = try await open([:])
        try await silent.client.configureSession(sessionID: "s", selection: small)
        #expect(await asked(of: silent.transport).isEmpty)
    }

    @Test("A session is put in the mode it has to begin in, when the agent has it", arguments: ["auto", "default"])
    func beginsInItsMode(now: String) async throws {
        let modes: JSONValue = .object([
            "currentModeId" : .string(now),
            "availableModes": .array(["auto", "default"].map { .object(["id": .string($0)]) }),
        ])
        let (_, transport) = try await open(["modes": modes], startingMode: "default")
        #expect(await asked(of: transport) == (now == "auto" ? [["session/set_mode", nil, "default"]] : []))
        #expect(await asked(of: try await open(["modes": modes], startingMode: "other").transport).isEmpty)
    }

    @Test("A level CoCo does not know is offered and set by the agent's own spelling")
    func setsAnUnknownEffort() async throws {
        let (client, transport) = try await open(["configOptions": .array([
            choice("m", "model", now: "big", of: ["big"]),
            choice("e", "thought_level", now: "low", of: ["Low", "Hyper"]),
        ])])
        let hyper = try #require(ReasoningEffort(rawValue: "Hyper"))
        #expect(await client.sessionOptions(sessionID: "s").availableModels.first?.efforts == [.low, hyper])
        try await client.configureSession(sessionID: "s", selection: ModelSelection(provider: .claudeCode, model: "big", effort: hyper))
        #expect(await asked(of: transport) == [["session/set_config_option", "e", "Hyper"]])
    }

    @Test("The efforts beside the models are there in whatever order they are told, and none are made up without them", arguments: ["model first", "effort first", "no effort"])
    func readsEffortsAsAntigravityTellsThem(order: String) async throws {
        // As `agy` 1.5.30 answers `session/new`, with fewer models.
        let models  = choice("model", "model", now: "gemini-4-neon", of: ["gemini-4-neon", "gemini-4-carbon"])
        let efforts = choice("thought_level", "thought_level", now: "high", of: ["low", "medium", "high", "xhigh"])
        let (client, _) = try await open([
            "configOptions": .array(order == "no effort" ? [models] : order == "model first" ? [models, efforts] : [efforts, models]),
            "models"       : .object([
                "currentModelId" : .string("gemini-4-neon-high"),
                "availableModels": .array([.object(["modelId": .string("gemini-4-neon-high"), "name": .string("Gemini Neon (High)")])]),
            ]),
        ], provider: .antigravity)
        let told = await client.sessionOptions(sessionID: "s")
        #expect(told.modelID == "gemini-4-neon" && told.availableModels.map(\.id) == ["gemini-4-neon", "gemini-4-carbon"])
        #expect(told.availableModels.first?.efforts == (order == "no effort" ? [] : [.low, .medium, .high, .xhigh]))
    }

    /// What `agy` 1.5.30 answers `session/new` with, and one model more that its older list says nothing of. The efforts
    /// are those of the model in use.
    private func antigravity(on model: String, efforts: [String]?) -> [String: JSONValue] {
        let models   = ["gemini-4-neon", "gemini-4-carbon", "gemini-pro-orchestrator", "gemini-pro-orchestrator-neon", "claude-opus-5-5", "new"]
        let variants = ["high", "xhigh", "medium", "low"].map { "gemini-4-neon-\($0)" }
            + ["medium", "high", "low"].map { "gemini-4-carbon-\($0)" }
            + ["gemini-pro-orchestrator-neon", "gemini-pro-orchestrator"]
            + ["low", "medium", "high"].map { "claude-opus-5-5-\($0)" }
        return [
            "configOptions": .array([choice("model", "model", now: model, of: models)]
                + (efforts.map { [choice("thought_level", "thought_level", now: "high", of: $0)] } ?? [])),
            "models"       : .object([
                "currentModelId" : .string("gemini-4-neon-high"),
                "availableModels": .array(variants.map { .object(["modelId": .string($0), "name": .string($0)]) }),
            ]),
        ]
    }

    private func efforts(in client: ACPClient) async -> [String: [ReasoningEffort]] {
        Dictionary(uniqueKeysWithValues: await client.sessionOptions(sessionID: "s").availableModels.map { ($0.id, $0.efforts) })
    }

    @Test("Each of Antigravity's models has its own efforts, whichever is in use, and one it says nothing of has none until it is")
    func tellsAntigravitysEffortsApart() async throws {
        let three: [ReasoningEffort] = [.low, .medium, .high]
        var expected: [String: [ReasoningEffort]] = [
            "gemini-4-neon": three + [.xhigh], "gemini-4-carbon": three, "claude-opus-5-5": three,
            "gemini-pro-orchestrator": [], "gemini-pro-orchestrator-neon": [], "new": [],
        ]
        let (client, transport) = try await open(antigravity(on: "gemini-4-neon", efforts: ["low", "medium", "high", "xhigh"]), provider: .antigravity)
        #expect(await efforts(in: client) == expected)

        // From then on it only tells the options, without the older list.
        func use(_ model: String, efforts: [String]?) async throws {
            let options = antigravity(on: model, efforts: efforts)["configOptions"] ?? .null
            try await transport.emitJSON(.object(["jsonrpc": .string("2.0"), "method": .string("session/update"), "params": .object([
                "sessionId": .string("s"), "update": .object(["sessionUpdate": .string("config_option_update"), "configOptions": options]),
            ])]))
            while await client.sessionOptions(sessionID: "s").modelID != model { try await Task.sleep(for: .milliseconds(1)) }
        }
        // One without efforts takes them from no other.
        try await use("gemini-pro-orchestrator", efforts: nil)
        #expect(await efforts(in: client) == expected)
        try await use("new", efforts: ["low", "deep"])
        expected["new"] = [.low, try #require(ReasoningEffort(rawValue: "deep"))]
        #expect(await efforts(in: client) == expected)
        try await use("gemini-4-carbon", efforts: ["low", "medium", "high"])
        #expect(await efforts(in: client) == expected)
    }

    @Test("An effort only another of Antigravity's models takes is not asked for")
    func asksForNoEffortOfAnotherModel() async throws {
        let (client, transport) = try await open(antigravity(on: "gemini-4-carbon", efforts: ["low", "medium", "high"]), provider: .antigravity)
        try await client.configureSession(sessionID: "s", selection: ModelSelection(provider: .antigravity, model: "gemini-4-carbon", effort: .xhigh))
        #expect(await asked(of: transport).isEmpty)
        try await client.configureSession(sessionID: "s", selection: ModelSelection(provider: .antigravity, model: "gemini-4-neon", effort: .xhigh))
        #expect(await asked(of: transport) == [
            ["session/set_config_option", "model", "gemini-4-neon"],
            ["session/set_config_option", "thought_level", "xhigh"],
        ])
    }

    @Test("The models of other agents, and of an Antigravity without its older list, all have the efforts told beside them", arguments: [ModelProvider.claudeCode, .openCode, .antigravity])
    func sharesTheEffortsOfOtherAgents(provider: ModelProvider) async throws {
        var session = antigravity(on: "gemini-4-neon", efforts: ["low", "xhigh"])
        if provider == .antigravity { session["models"] = nil }
        let (client, _) = try await open(session, provider: provider)
        #expect(Set(await efforts(in: client).values) == [[.low, .xhigh]])
    }

    @Test("A session is in the mode that was chosen, and back in its first when none is any more")
    func setsTheChosenMode() async throws {
        let modes: JSONValue = .object([
            "currentModeId" : .string("ask"),
            "availableModes": .array(["ask", "code"].map { .object(["id": .string($0), "name": .string($0.capitalized)]) }),
        ])
        let (client, transport) = try await open(["modes": modes])
        func choose(_ mode: String?) async throws {
            try await client.configureSession(sessionID: "s", selection: ModelSelection(provider: .gemini, model: "", permissionMode: mode))
        }
        #expect(await client.sessionOptions(sessionID: "s").permissionModes?.offered.map(\.title) == ["Ask", "Code"])
        try await choose(nil)
        #expect(await asked(of: transport).isEmpty)

        try await choose("code")
        try await choose("code")
        try await choose(nil)
        #expect(await asked(of: transport) == [["session/set_mode", nil, "code"], ["session/set_mode", nil, "ask"]])

        // Nothing runs in another mode than the one that was chosen.
        await #expect(throws: ProviderError.self) { try await choose("yolo") }
        #expect(await asked(of: transport).count == 2)

        // The agent's own change stays while nothing is chosen.
        try await transport.emitJSON(.object(["jsonrpc": .string("2.0"), "method": .string("session/update"), "params": .object([
            "sessionId": .string("s"), "update": .object(["sessionUpdate": .string("current_mode_update"), "currentModeId": .string("code")]),
        ])]))
        while await client.sessionOptions(sessionID: "s").permissionModes?.current != "code" { try await Task.sleep(for: .milliseconds(1)) }
        try await choose(nil)
        #expect(await asked(of: transport).count == 2)
        #expect(await client.sessionOptions(sessionID: "s").permissionModes?.resting == "code")

        let silent = try await open([:])
        #expect(await silent.client.sessionOptions(sessionID: "s").permissionModes == nil)
        await #expect(throws: ProviderError.self) {
            try await silent.client.configureSession(sessionID: "s", selection: ModelSelection(provider: .gemini, model: "", permissionMode: "code"))
        }
    }

    @Test("A stop never overtakes the prompt it stops")
    func stopsAfterItsPrompt() async throws {
        let (client, transport) = try await open([:], diagnostics: ProviderDiagnosticsStore())
        for _ in 0..<20 {
            // At once, so that the prompt is with the client before the stop is.
            let turn = Task.immediate { try await client.prompt(sessionID: "s", blocks: [.text("go")]) }
            try await client.cancel(sessionID: "s")
            turn.cancel()
        }
        while await transport.sentMessages().count < 42 { await Task.yield() }
        #expect(await asked(of: transport).compactMap(\.first) == (0..<40).map { $0.isMultiple(of: 2) ? "session/prompt" : "session/cancel" })
        await client.disconnect()
    }
}
