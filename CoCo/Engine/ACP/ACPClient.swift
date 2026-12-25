import Foundation

/// JSON-RPC 2.0 ACP client managing handshake, sessions, MCP server injection, streaming updates,
/// and agent-initiated permission requests over an `ACPTransport`.
actor ACPClient: ACPClientProtocol {

    let provider: ModelProvider
    let updates : AsyncStream<ACPSessionUpdate>

    private let transport        : any ACPTransport
    private let permissionHandler: (any ACPPermissionHandling)?
    private let diagnostics      : ProviderDiagnosticsStore?
    private let clientName       : String
    private let clientVersion    : String
    private let requestTimeout   : Duration
    /// The mode a session begins in where the agent has it, as some begin in one that asks for no approval.
    private let startingMode     : String?
    private let updatesYield     : AsyncStream<ACPSessionUpdate>.Continuation
    private let encoder          = JSONEncoder()
    private let decoder          = JSONDecoder()

    private var state                     : ACPConnectionState = .disconnected
    private var nextRequestID             : Int = 1
    private var transportGeneration       : Int = 0
    private var pendingRequests           : [Int: AsyncStream<Result<JSONValue, ACPError>>.Continuation] = [:]
    private var readerTask                : Task<Void, Never>?
    private var advertisedOptionsBySession: [String: ACPSessionOptions] = [:]
    /// What each agent calls the two options CoCo sets.
    private var optionIDsBySession        : [String: (model: String?, effort: String?)] = [:]
    private var knownRemoteSessionIDs     : Set<String> = []
    private var usageBySession            : [String: TurnUsage] = [:]
    /// The tool calls under way, by session and ID: a permission request may name one and say nothing else.
    private var callsBySession            : [String: [String: ACPToolCallUpdate]] = [:]

    init(
        provider         : ModelProvider,
        transport        : any ACPTransport,
        permissionHandler: (any ACPPermissionHandling)? = nil,
        diagnostics      : ProviderDiagnosticsStore? = nil,
        clientName       : String = "CoCo",
        clientVersion    : String = "0.1.0",
        requestTimeout   : Duration = .seconds(20),
        startingMode     : String? = nil
    ) {
        self.provider          = provider
        self.transport         = transport
        self.permissionHandler = permissionHandler
        self.diagnostics       = diagnostics
        self.clientName        = clientName
        self.clientVersion     = clientVersion
        self.requestTimeout    = requestTimeout
        self.startingMode      = startingMode

        var capturedContinuation: AsyncStream<ACPSessionUpdate>.Continuation?
        self.updates = AsyncStream<ACPSessionUpdate> { continuation in
            capturedContinuation = continuation
        }
        guard let continuation = capturedContinuation else {
            preconditionFailure("AsyncStream builder must run synchronously")
        }
        self.updatesYield = continuation
    }

    func connectionState() async -> ACPConnectionState {
        state
    }

    func connect() async throws(ACPError) {
        if state.isReady { return }

        setState(.starting)
        do {
            try await transport.start()
        } catch {
            setState(.failed(reason: error.localizedDescription))
            throw error
        }

        readerTask?.cancel()
        transportGeneration += 1
        let generation = transportGeneration
        let incoming = transport.incomingLines
        readerTask = Task { [weak self] in
            for await line in incoming {
                await self?.handleIncomingLine(line, generation: generation)
            }
            await self?.handleTransportClosed(generation: generation)
        }

        setState(.initializing)
        do {
            // Advertise only implemented client capabilities (permission requests only).
            let params: JSONValue = .object([
                "protocolVersion"   : .number(Double(ACPProtocolVersion.current)),
                "clientCapabilities": .object([:]),
                "clientInfo": .object([
                    "name"   : .string(clientName),
                    "version": .string(clientVersion),
                ]),
            ])
            let started = ContinuousClock.now
            let result = try await sendRequest(
                method : "initialize",
                params : params,
                timeout: requestTimeout
            )
            if let serverVersion = result["protocolVersion"]?.intValue,
               serverVersion > ACPProtocolVersion.current {
                throw ACPError.invalidResponse(
                    "Unsupported ACP protocol version \(serverVersion) (client supports \(ACPProtocolVersion.current))."
                )
            }
            let capabilities = ACPAgentCapabilities(json: result["agentCapabilities"])
            let agentName    = result["agentInfo"]?["name"]?.stringValue
            await recordDiagnostic(
                phase   : .initialize,
                direction: .incoming,
                kind    : "initialize",
                outcome : "ok",
                duration: ContinuousClock.now - started
            )
            setState(
                .ready(
                    agentName   : agentName,
                    capabilities: capabilities
                )
            )
        } catch let error as ACPError {
            transportGeneration += 1
            readerTask?.cancel()
            readerTask = nil
            await transport.stop()
            await recordDiagnostic(
                phase    : .initialize,
                direction: .incoming,
                kind     : "initialize",
                outcome  : "failed",
                withheld : true
            )
            setState(.failed(reason: error.localizedDescription))
            updatesYield.finish()
            throw error
        } catch {
            let wrapped = ACPError.transportFailed(error.localizedDescription)
            transportGeneration += 1
            readerTask?.cancel()
            readerTask = nil
            await transport.stop()
            await recordDiagnostic(
                phase    : .initialize,
                direction: .incoming,
                kind     : "initialize",
                outcome  : "failed",
                withheld : true
            )
            setState(.failed(reason: wrapped.localizedDescription))
            updatesYield.finish()
            throw wrapped
        }
    }

    func disconnect() async {
        readerTask?.cancel()
        readerTask = nil
        failAllPending(with: .cancelled)
        optionIDsBySession.removeAll()
        advertisedOptionsBySession.removeAll()
        knownRemoteSessionIDs.removeAll()
        usageBySession.removeAll()
        callsBySession.removeAll()
        await transport.stop()
        setState(.disconnected)
        updatesYield.finish()
    }

    func newSession(
        cwd       : String,
        mcpServers: [MCPServerConfig]
    ) async throws(ACPError) -> String {
        guard state.isReady else {
            throw .processNotRunning
        }
        let enabledServers = mcpServers
            .filter(\.isEnabled)
            .map { $0.acpJSONValue() }
        let params: JSONValue = .object([
            "cwd"       : .string(cwd),
            "mcpServers": .array(enabledServers),
        ])
        let started = ContinuousClock.now
        let result = try await sendRequest(
            method : "session/new",
            params : params,
            timeout: requestTimeout
        )
        guard let sessionID = result["sessionId"]?.stringValue else {
            await recordDiagnostic(
                phase    : .session,
                direction: .incoming,
                kind     : "session/new",
                outcome  : "invalid_response",
                duration : ContinuousClock.now - started
            )
            throw .invalidResponse("Missing sessionId in session/new result")
        }
        noteOptions(in: result, of: sessionID)
        try await begin(in: result["modes"], of: sessionID)
        knownRemoteSessionIDs.insert(sessionID)
        await recordDiagnostic(
            phase    : .session,
            direction: .incoming,
            kind     : "session/new",
            outcome  : "ok",
            duration : ContinuousClock.now - started
        )
        return sessionID
    }

    func remoteSessionID(for sessionID: String) async -> String? {
        knownRemoteSessionIDs.contains(sessionID) ? sessionID : nil
    }

    func lastTurnUsage(for sessionID: String) async -> TurnUsage? {
        usageBySession[sessionID]
    }

    private func begin(in modes: JSONValue?, of sessionID: String) async throws(ACPError) {
        guard let startingMode, modes?["currentModeId"]?.stringValue != startingMode,
              modes?["availableModes"]?.arrayValue?.contains(where: { $0["id"]?.stringValue == startingMode }) == true else {
            return
        }
        _ = try await sendRequest(
            method : "session/set_mode",
            params : .object(["sessionId": .string(sessionID), "modeId": .string(startingMode)]),
            timeout: requestTimeout
        )
    }

    func sessionOptions(sessionID: String) async -> ACPSessionOptions {
        advertisedOptionsBySession[sessionID] ?? .providerDefault
    }

    /// Sets what differs from what the session has. An agent that offers no choice keeps its own.
    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ACPError) {
        guard state.isReady else {
            throw .processNotRunning
        }

        let model   = selection.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let current = advertisedOptionsBySession[sessionID] ?? .providerDefault
        if !model.isEmpty, model != current.modelID {
            if let option = optionIDsBySession[sessionID]?.model {
                try await setOption(option, to: model, in: sessionID)
            } else if !current.availableModels.isEmpty {
                // The older way, the only one Gemini CLI has.
                _ = try await sendRequest(
                    method : "session/set_model",
                    params : .object(["sessionId": .string(sessionID), "modelId": .string(model)]),
                    timeout: requestTimeout
                )
                noteOptions(in: .object(["modelId": .string(model)]), of: sessionID)
            }
        }
        // After the model, as each has levels of its own.
        let updated = advertisedOptionsBySession[sessionID] ?? .providerDefault
        if let option = optionIDsBySession[sessionID]?.effort,
           selection.effort != updated.reasoningEffort,
           updated.availableModels.contains(where: { $0.efforts.contains(selection.effort) }) {
            try await setOption(option, to: selection.effort.rawValue, in: sessionID)
        }
    }

    private func setOption(
        _ option    : String,
        to value    : String,
        in sessionID: String
    ) async throws(ACPError) {
        let result = try await sendRequest(
            method : "session/set_config_option",
            params : .object([
                "sessionId": .string(sessionID),
                "configId" : .string(option),
                "value"    : .string(value),
            ]),
            timeout: requestTimeout
        )
        noteOptions(in: result, of: sessionID)
    }

    /// Keeps the options `message` tells of. `configOptions` comes first: what the older `models` says beside it goes
    /// by other names.
    private func noteOptions(in message: JSONValue, of sessionID: String) {
        var message = message
        if let options = message["configOptions"]?.arrayValue {
            var ids: (model: String?, effort: String?) = (nil, nil)
            for option in options {
                switch option["category"]?.stringValue ?? option["id"]?.stringValue {
                case "model":         ids.model  = ids.model ?? option["id"]?.stringValue
                case "thought_level": ids.effort = ids.effort ?? option["id"]?.stringValue
                default:              break
                }
            }
            optionIDsBySession[sessionID] = ids
            message = .object(["configOptions": .array(options)])
        }
        if let parsed = Self.parseSessionOptions(
            from                    : message,
            advertisesDynamicOptions: true,
            fallback                : advertisedOptionsBySession[sessionID]
        ) {
            advertisedOptionsBySession[sessionID] = parsed
        }
    }

    @discardableResult
    func prompt(
        sessionID: String,
        blocks   : [ACPContentBlock]
    ) async throws(ACPError) -> String {
        do throws(ACPError) {
            let stopReason = try await answer(sessionID: sessionID, blocks: blocks)
            updatesYield.yield(.turnCompleted(sessionID: sessionID, stopReason: stopReason))
            return stopReason
        } catch {
            updatesYield.yield(.turnCompleted(sessionID: sessionID, stopReason: "error"))
            throw error
        }
    }

    private func answer(
        sessionID: String,
        blocks   : [ACPContentBlock]
    ) async throws(ACPError) -> String {
        guard state.isReady else {
            throw .processNotRunning
        }
        let params: JSONValue = .object([
            "sessionId": .string(sessionID),
            "prompt"   : .array(blocks.map { $0.jsonValue() }),
        ])
        // What the agent said in an earlier turn is not this turn's.
        usageBySession[sessionID] = nil
        callsBySession[sessionID] = nil
        let result = try await sendRequest(
            method: "session/prompt",
            params: params
        )
        return result["stopReason"]?.stringValue ?? "end_turn"
    }

    func cancel(sessionID: String) async throws(ACPError) {
        let params: JSONValue = .object([
            "sessionId": .string(sessionID),
        ])
        try await sendNotification(
            method: "session/cancel",
            params: params
        )
    }

    func respondToPermission(
        requestID: ACPRequestID,
        optionID : String?
    ) async throws(ACPError) {
        let outcome: JSONValue = if let optionID {
            .object([
                "outcome" : .string("selected"),
                "optionId": .string(optionID),
            ])
        } else {
            .object([
                "outcome": .string("cancelled"),
            ])
        }
        let response: JSONValue = .object([
            "jsonrpc": .string("2.0"),
            "id"     : requestID.jsonValue,
            "result" : .object([
                "outcome": outcome,
            ]),
        ])
        try await sendJSON(response)
    }

    // MARK: - JSON-RPC Framing

    private func sendRequest(
        method : String,
        params : JSONValue,
        timeout: Duration? = nil
    ) async throws(ACPError) -> JSONValue {
        let requestID = nextRequestID
        nextRequestID += 1

        let payload: JSONValue = .object([
            "jsonrpc": .string("2.0"),
            "id"     : .number(Double(requestID)),
            "method" : .string(method),
            "params" : params,
        ])

        let data: Data
        do {
            data = try encoder.encode(payload)
        } catch {
            throw .encodingFailed(error.localizedDescription)
        }

        let timeoutTask: Task<Void, Never>?
        if let timeout {
            timeoutTask = Task { [weak self] in
                do {
                    try await Task.sleep(for: timeout)
                } catch {
                    return
                }
                await self?.failPending(
                    requestID: requestID,
                    with     : .timeout(method: method)
                )
            }
        } else {
            timeoutTask = nil
        }
        defer { timeoutTask?.cancel() }

        let (answers, answer) = AsyncStream<Result<JSONValue, ACPError>>.makeStream()
        pendingRequests[requestID] = answer
        defer { pendingRequests[requestID] = nil }
        // Before anything else is waited for: what is said first leaves first, so a cancel never overtakes its prompt.
        try await transport.sendLine(data)
        await recordDiagnostic(
            phase        : method == "initialize" ? .initialize : .request,
            direction    : .outgoing,
            kind         : method,
            correlationID: String(requestID),
            outcome      : "sent"
        )
        // In a task of its own, as the one that asks may be cancelled while the agent still works on it.
        guard let result = await Task(operation: { await answers.first { _ in true } }).value else {
            throw .processNotRunning
        }
        return try result.get()
    }

    private func failPending(
        requestID: Int,
        with error: ACPError
    ) {
        pendingRequests[requestID]?.yield(.failure(error))
    }

    private func sendNotification(
        method: String,
        params: JSONValue
    ) async throws(ACPError) {
        let payload: JSONValue = .object([
            "jsonrpc": .string("2.0"),
            "method" : .string(method),
            "params" : params,
        ])
        try await sendJSON(payload)
    }

    private func sendJSON(_ value: JSONValue) async throws(ACPError) {
        let data: Data
        do {
            data = try encoder.encode(value)
        } catch {
            throw .encodingFailed(error.localizedDescription)
        }
        try await transport.sendLine(data)
    }

    private func setState(_ next: ACPConnectionState) {
        guard state != next else { return }
        state = next
        updatesYield.yield(
            .connectionStateChanged(
                provider: provider,
                state   : next
            )
        )
    }

    private func handleIncomingLine(
        _ data    : Data,
        generation: Int
    ) async {
        guard generation == transportGeneration else { return }
        guard let message = try? decoder.decode(JSONValue.self, from: data) else {
            await recordDiagnostic(
                phase    : .transport,
                direction: .incoming,
                kind     : "unreadable line (\(data.count) bytes)",
                outcome  : "skipped",
                withheld : true
            )
            return
        }

        // Response to an outgoing request
        if message["method"] == nil, let id = message["id"]?.intValue {
            guard let answer = pendingRequests[id] else { return }
            if let error = message["error"] {
                let code    = error["code"]?.intValue ?? -1
                let detail  = error["message"]?.stringValue ?? "Unknown RPC error"
                answer.yield(.failure(.rpcError(code: code, message: detail)))
            } else {
                answer.yield(.success(message["result"] ?? .null))
            }
            return
        }

        guard let method = message["method"]?.stringValue else { return }
        let params = message["params"] ?? .null

        // Agent-initiated request (has `id` + `method`)
        if let requestID = ACPRequestID(message["id"]) {
            handleAgentRequest(
                id    : requestID,
                method: method,
                params: params
            )
            return
        }

        // Agent notification (no `id`)
        if method == "session/update" {
            handleSessionUpdate(params)
        }
    }

    private func handleSessionUpdate(_ params: JSONValue) {
        guard let sessionID = params["sessionId"]?.stringValue,
              let update = params["update"] else { return }

        let kind = update["sessionUpdate"]?.stringValue
            ?? update["type"]?.stringValue
            ?? ""

        switch kind {
        case "agent_message_chunk", "agent_message":
            if let text = Self.extractText(from: update) {
                updatesYield.yield(
                    .agentMessageChunk(
                        sessionID: sessionID,
                        text     : text
                    )
                )
            }

        case "agent_thought_chunk", "agent_thought":
            if let text = Self.extractText(from: update) {
                updatesYield.yield(
                    .agentThoughtChunk(
                        sessionID: sessionID,
                        text     : text
                    )
                )
            }

        case "tool_call":
            if let toolCall = ACPToolCallUpdate(json: update) {
                note(toolCall, in: sessionID)
                updatesYield.yield(
                    .toolCall(
                        sessionID: sessionID,
                        update   : toolCall
                    )
                )
            }

        case "tool_call_update":
            if let toolCall = ACPToolCallUpdate(json: update) {
                note(toolCall, in: sessionID)
                updatesYield.yield(
                    .toolCallUpdate(
                        sessionID: sessionID,
                        update   : toolCall
                    )
                )
            }

        case "plan":
            let entries = update["entries"]?.arrayValue?.compactMap { entry in
                entry["content"]?.stringValue ?? entry["title"]?.stringValue
            } ?? []
            if !entries.isEmpty {
                updatesYield.yield(
                    .plan(
                        sessionID: sessionID,
                        entries  : entries
                    )
                )
            }

        case "usage_update":
            let usage = TurnUsage(acpUpdate: update)
            usageBySession[sessionID] = usage
            if let tokens = usage.contextTokens {
                updatesYield.yield(.contextUpdated(sessionID: sessionID, tokens: tokens, window: usage.contextWindow))
            }

        case "config_option_update", "current_model_update":
            noteOptions(in: update, of: sessionID)

        default:
            break
        }
    }

    /// Keeps the newest state of a call until it ends, and returns it. Done here, where messages are read in the
    /// order they came, so a request always finds the call announced before it.
    @discardableResult
    private func note(_ update: ACPToolCallUpdate, in sessionID: String) -> ACPToolCallUpdate {
        let call    = update.merged(into: callsBySession[sessionID]?[update.toolCallID])
        let isEnded = call.status == .completed || call.status == .failed
        callsBySession[sessionID, default: [:]][call.toolCallID] = isEnded ? nil : call
        return call
    }

    private func handleAgentRequest(
        id    : ACPRequestID,
        method: String,
        params: JSONValue
    ) {
        if method == "session/request_permission" {
            let sessionID = params["sessionId"]?.stringValue ?? ""
            let toolCall  = params["toolCall"].flatMap(ACPToolCallUpdate.init(json:)).map { note($0, in: sessionID) }
            let options   = params["options"]?.arrayValue?.compactMap(ACPPermissionOption.init(json:)) ?? []
            let request   = ACPPermissionRequest(
                requestID: id,
                sessionID: sessionID,
                toolCall : toolCall,
                options  : options,
                provider : provider
            )
            updatesYield.yield(.permissionRequested(request))

            if let handler = permissionHandler {
                Task { [weak self] in
                    let optionID = await handler.chooseOption(for: request)
                    try? await self?.respondToPermission(
                        requestID: id,
                        optionID : optionID
                    )
                }
            }
            return
        }

        // Unsupported agent-initiated method returns JSON-RPC Method Not Found.
        let errorResponse: JSONValue = .object([
            "jsonrpc": .string("2.0"),
            "id"     : id.jsonValue,
            "error"  : .object([
                "code"   : .number(-32601),
                "message": .string("Method not implemented by CoCo: \(method)"),
            ]),
        ])
        Task { [weak self] in
            try? await self?.sendJSON(errorResponse)
        }
    }

    private func handleTransportClosed(generation: Int) {
        guard generation == transportGeneration else { return }
        failAllPending(with: .processNotRunning)
        optionIDsBySession.removeAll()
        advertisedOptionsBySession.removeAll()
        knownRemoteSessionIDs.removeAll()
        usageBySession.removeAll()
        callsBySession.removeAll()
        if case .failed = state {
            // Preserve explicit failure state across EOF teardown.
        } else if state != .disconnected {
            setState(.disconnected)
        }
        Task { [weak self] in
            await self?.recordDiagnostic(
                phase    : .transport,
                direction: .incoming,
                kind     : "eof",
                outcome  : "closed"
            )
        }
        updatesYield.finish()
    }

    private func recordDiagnostic(
        phase        : ACPDiagnosticEvent.Phase,
        direction    : ACPDiagnosticEvent.Direction,
        kind         : String,
        correlationID: String? = nil,
        outcome      : String,
        duration     : Duration? = nil,
        withheld     : Bool = false
    ) async {
        guard let diagnostics else { return }
        let durationMs = duration.map { value in
            let components = value.components
            return Double(components.seconds) * 1000.0 + Double(components.attoseconds) / 1e15
        }
        await diagnostics.record(
            ACPDiagnosticEvent(
                provider       : provider,
                phase          : phase,
                direction      : direction,
                kind           : kind,
                correlationID  : correlationID,
                durationMs     : durationMs,
                outcome        : outcome,
                withheldContent: withheld
            )
        )
    }

    private func failAllPending(with error: ACPError) {
        for answer in pendingRequests.values { answer.yield(.failure(error)) }
    }

    private static func extractText(from update: JSONValue) -> String? {
        if let text = update["content"]?["text"]?.stringValue, !text.isEmpty {
            return text
        }
        if let text = update["text"]?.stringValue, !text.isEmpty {
            return text
        }
        return nil
    }

    // MARK: - Session Options Parsing

    private static func parseSessionOptions(
        from json               : JSONValue,
        advertisesDynamicOptions: Bool,
        fallback                : ACPSessionOptions? = nil
    ) -> ACPSessionOptions? {
        var modelID         : String?
        var reasoningEffort : ReasoningEffort?
        var models          : [ModelInfo] = []
        var sawModelsField  = false
        var sessionEfforts  : [ReasoningEffort] = []
        var sawAnyOptionData = false

        // Top-level model / effort fields
        if let rawModel = trimmedNonEmpty(json["currentModelId"]?.stringValue)
            ?? trimmedNonEmpty(json["modelId"]?.stringValue)
            ?? trimmedNonEmpty(json["model"]?.stringValue) {
            modelID = rawModel
            sawAnyOptionData = true
        }
        if let effort = parseEffort(json["reasoningEffort"]?.stringValue ?? json["effort"]?.stringValue) {
            reasoningEffort = effort
            sawAnyOptionData = true
        }

        // `models` field (object or array)
        if let modelsNode = json["models"] {
            sawAnyOptionData = true
            switch modelsNode {
            case .object:
                if modelID == nil,
                   let rawModel = trimmedNonEmpty(modelsNode["currentModelId"]?.stringValue)
                    ?? trimmedNonEmpty(modelsNode["modelId"]?.stringValue) {
                    modelID = rawModel
                }
                if let array = modelsNode["availableModels"]?.arrayValue ?? modelsNode["models"]?.arrayValue {
                    models = parseModelList(array)
                    sawModelsField = true
                }
            case .array(let array):
                models = parseModelList(array)
                sawModelsField = true
            default:
                break
            }
        }

        // `options` field (object or ACP config option array)
        if let optionsNode = json["options"] {
            sawAnyOptionData = true
            switch optionsNode {
            case .object:
                if modelID == nil,
                   let rawModel = trimmedNonEmpty(optionsNode["currentModelId"]?.stringValue)
                    ?? trimmedNonEmpty(optionsNode["modelId"]?.stringValue)
                    ?? trimmedNonEmpty(optionsNode["model"]?.stringValue) {
                    modelID = rawModel
                }
                if reasoningEffort == nil,
                   let effort = parseEffort(optionsNode["reasoningEffort"]?.stringValue ?? optionsNode["effort"]?.stringValue) {
                    reasoningEffort = effort
                }
                if let array = optionsNode["availableModels"]?.arrayValue ?? optionsNode["models"]?.arrayValue {
                    models = parseModelList(array)
                    sawModelsField = true
                }
                if let effortArray = optionsNode["efforts"]?.arrayValue ?? optionsNode["reasoningEfforts"]?.arrayValue {
                    sessionEfforts = parseEffortList(effortArray)
                }
            case .array(let descriptors):
                let parsed = parseConfigOptionDescriptors(descriptors)
                if modelID == nil { modelID = parsed.modelID }
                if reasoningEffort == nil { reasoningEffort = parsed.reasoningEffort }
                if parsed.sawModels {
                    models = parsed.models
                    sawModelsField = true
                }
                if !parsed.efforts.isEmpty {
                    sessionEfforts = parsed.efforts
                }
            default:
                break
            }
        }

        // `configOptions` field (ACP config option array)
        if let descriptors = json["configOptions"]?.arrayValue {
            sawAnyOptionData = true
            let parsed = parseConfigOptionDescriptors(descriptors)
            if modelID == nil { modelID = parsed.modelID }
            if reasoningEffort == nil { reasoningEffort = parsed.reasoningEffort }
            if parsed.sawModels {
                models = parsed.models
                sawModelsField = true
            }
            if !parsed.efforts.isEmpty {
                sessionEfforts = parsed.efforts
            }
        }

        guard sawAnyOptionData else { return nil }

        var resolvedModels = sawModelsField ? models : (fallback?.availableModels ?? [])
        if !sessionEfforts.isEmpty, !resolvedModels.isEmpty {
            resolvedModels = resolvedModels.map { model in
                guard model.efforts.isEmpty else { return model }
                return ModelInfo(
                    id           : model.id,
                    title        : model.title,
                    efforts      : sessionEfforts,
                    defaultEffort: model.defaultEffort,
                    contextWindow: model.contextWindow,
                    isDeprecated : model.isDeprecated
                )
            }
        }

        return ACPSessionOptions(
            modelID                 : modelID ?? fallback?.modelID,
            reasoningEffort         : reasoningEffort ?? fallback?.reasoningEffort,
            availableModels         : resolvedModels,
            advertisesDynamicOptions: advertisesDynamicOptions
        )
    }

    private static func parseModelList(_ array: [JSONValue]) -> [ModelInfo] {
        var result: [ModelInfo] = []
        var seenIDs: Set<String> = []
        for entry in array {
            guard let id = trimmedNonEmpty(entry["modelId"]?.stringValue ?? entry["id"]?.stringValue),
                  seenIDs.insert(id).inserted else {
                continue
            }
            let title = trimmedNonEmpty(
                entry["name"]?.stringValue
                    ?? entry["title"]?.stringValue
                    ?? entry["label"]?.stringValue
            ) ?? id
            let efforts = parseEffortList(
                entry["efforts"]?.arrayValue
                    ?? entry["reasoningEfforts"]?.arrayValue
                    ?? entry["supportedEfforts"]?.arrayValue
                    ?? []
            )
            let defaultEffort = parseEffort(
                entry["defaultEffort"]?.stringValue
                    ?? entry["default_effort"]?.stringValue
            )
            let rawContext = entry["contextWindow"]?.intValue
                ?? entry["context_window"]?.intValue
                ?? entry["maxContextTokens"]?.intValue
            let contextWindow = rawContext.flatMap { $0 > 0 ? $0 : nil }
            let isDeprecated = entry["isDeprecated"]?.boolValue
                ?? entry["deprecated"]?.boolValue
                ?? false

            result.append(
                ModelInfo(
                    id           : id,
                    title        : title,
                    efforts      : efforts,
                    defaultEffort: defaultEffort,
                    contextWindow: contextWindow,
                    isDeprecated : isDeprecated
                )
            )
        }
        return result
    }

    private static func parseConfigOptionDescriptors(
        _ descriptors: [JSONValue]
    ) -> (modelID: String?, reasoningEffort: ReasoningEffort?, models: [ModelInfo], sawModels: Bool, efforts: [ReasoningEffort]) {
        var modelID        : String?
        var reasoningEffort: ReasoningEffort?
        var models         : [ModelInfo] = []
        var sawModels      = false
        var efforts        : [ReasoningEffort] = []

        for descriptor in descriptors {
            let category = (descriptor["category"]?.stringValue ?? "").lowercased()
            let id       = (descriptor["id"]?.stringValue ?? "").lowercased()
            let current  = trimmedNonEmpty(descriptor["currentValue"]?.stringValue)

            if category == "model" || id == "model" {
                if let current { modelID = current }
                if let rawOptions = descriptor["options"]?.arrayValue {
                    models = parseOptionModels(flattenConfigOptions(rawOptions))
                    sawModels = true
                }
            } else if category == "thought_level"
                || id == "thought_level"
                || id == "reasoning_effort"
                || id == "effort" {
                if let effort = parseEffort(current) {
                    reasoningEffort = effort
                }
                if let rawOptions = descriptor["options"]?.arrayValue {
                    let values = flattenConfigOptions(rawOptions).compactMap { entry -> ReasoningEffort? in
                        parseEffort(entry["value"]?.stringValue ?? entry["id"]?.stringValue)
                    }
                    efforts = deduplicateEfforts(values)
                }
            }
        }
        return (modelID, reasoningEffort, models, sawModels, efforts)
    }

    private static func flattenConfigOptions(_ array: [JSONValue]) -> [JSONValue] {
        var flattened: [JSONValue] = []
        for entry in array {
            if let nested = entry["options"]?.arrayValue {
                flattened.append(contentsOf: nested)
            } else {
                flattened.append(entry)
            }
        }
        return flattened
    }

    private static func parseOptionModels(_ array: [JSONValue]) -> [ModelInfo] {
        var result: [ModelInfo] = []
        var seenIDs: Set<String> = []
        for entry in array {
            guard let id = trimmedNonEmpty(
                entry["value"]?.stringValue
                    ?? entry["modelId"]?.stringValue
                    ?? entry["id"]?.stringValue
            ),
                  seenIDs.insert(id).inserted else {
                continue
            }
            let title = trimmedNonEmpty(
                entry["name"]?.stringValue
                    ?? entry["label"]?.stringValue
                    ?? entry["title"]?.stringValue
            ) ?? id
            result.append(ModelInfo(id: id, title: title, efforts: []))
        }
        return result
    }

    private static func parseEffortList(_ array: [JSONValue]) -> [ReasoningEffort] {
        let parsed = array.compactMap { entry -> ReasoningEffort? in
            parseEffort(entry.stringValue ?? entry["value"]?.stringValue ?? entry["id"]?.stringValue)
        }
        return deduplicateEfforts(parsed)
    }

    private static func deduplicateEfforts(_ values: [ReasoningEffort]) -> [ReasoningEffort] {
        var result: [ReasoningEffort] = []
        var seen: Set<ReasoningEffort> = []
        for value in values where seen.insert(value).inserted {
            result.append(value)
        }
        return result
    }

    private static func parseEffort(_ raw: String?) -> ReasoningEffort? {
        guard let trimmed = trimmedNonEmpty(raw) else { return nil }
        return ReasoningEffort(rawValue: trimmed.lowercased())
    }

    private static func trimmedNonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
