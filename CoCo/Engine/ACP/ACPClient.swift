import Foundation

/// JSON-RPC 2.0 ACP client managing handshake, sessions, MCP server injection, streaming updates,
/// and agent-initiated permission requests over an `ACPTransport`.
actor ACPClient: ACPClientProtocol {

    /// More words for the turn under way, sent as a prompt of their own.
    private struct FollowUp {

        let id     : UUID
        let answer : Task<JSONValue, any Error>
        /// Told once: the agent took it when it answers the prompt before it.
        let isTaken: AsyncStream<Bool>.Continuation
    }

    let provider: ModelProvider
    let updates : AsyncStream<ACPSessionUpdate>

    private let transport        : any ACPTransport
    private let permissionHandler: (any ACPPermissionHandling)?
    private let diagnostics      : ProviderDiagnosticsStore?
    private let clientName       : String
    private let clientVersion    : String
    private let requestTimeout   : Duration
    /// The agent takes a second prompt as more words for the first, which it then answers at once.
    private let steersByPrompting: Bool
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
    private var permissionModesBySession  : [String: PermissionModes] = [:]
    /// What each agent calls the two options CoCo sets.
    private var optionIDsBySession        : [String: (model: String?, effort: String?)] = [:]
    /// The turn under way in each session.
    private var turns                     : [String: UUID] = [:]
    private var followUps                 : [String: [FollowUp]] = [:]
    /// Sessions that tell their past while they are loaded, which the chat already shows.
    private var loadingSessions           : Set<String> = []
    private var lastMessageIDs            : [String: String] = [:]
    private var knownRemoteSessionIDs     : Set<String> = []
    private var usageBySession            : [String: TurnUsage] = [:]
    /// The agent named ways to sign in, so what it refuses with `authRequired` is for want of that.
    private var offersSignIn              = false
    /// The tool calls under way, by session and ID: a permission request may name one and say nothing else.
    private var callsBySession            : [String: [String: ACPToolCallUpdate]] = [:]
    /// What the agent asked the person and still waits for.
    private var asking                    : [ACPRequestID: (sessionID: String, task: Task<Void, Never>)] = [:]

    init(
        provider         : ModelProvider,
        transport        : any ACPTransport,
        permissionHandler: (any ACPPermissionHandling)? = nil,
        diagnostics      : ProviderDiagnosticsStore? = nil,
        clientName       : String = "CoCo",
        clientVersion    : String = "0.1.0",
        requestTimeout   : Duration = .seconds(20),
        steersByPrompting: Bool = false,
        startingMode     : String? = nil
    ) {
        self.provider          = provider
        self.transport         = transport
        self.permissionHandler = permissionHandler
        self.diagnostics       = diagnostics
        self.clientName        = clientName
        self.clientVersion     = clientVersion
        self.requestTimeout    = requestTimeout
        self.steersByPrompting = steersByPrompting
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
            // Advertise only implemented client capabilities. Told of `elicitation`, an agent asks its questions with a
            // form, which somebody has to be there to answer.
            let abilities: [String: JSONValue] = permissionHandler == nil ? [:] : ["elicitation": .object(["form": .object([:])])]
            let params: JSONValue = .object([
                "protocolVersion"   : .number(Double(ACPProtocolVersion.current)),
                "clientCapabilities": .object(abilities),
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
            var capabilities = ACPAgentCapabilities(json: result["agentCapabilities"])
            capabilities.steering = steersByPrompting || result["_meta"]?["steering"]?["supported"]?.boolValue == true
            offersSignIn = result["authMethods"]?.arrayValue?.isEmpty == false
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
        withdrawQuestions()
        failAllPending(with: .cancelled)
        optionIDsBySession.removeAll()
        lastMessageIDs.removeAll()
        advertisedOptionsBySession.removeAll()
        permissionModesBySession.removeAll()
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

    func openSession(
        cwd        : String,
        mcpServers : [MCPServerConfig],
        from origin: SessionOrigin
    ) async throws(ACPError) -> OpenedSession {
        if let (method, id) = reopening(origin) {
            // Only the one picked up: a turn may be under way in the one a fork leaves behind.
            if case .resume = origin { loadingSessions.insert(id) }
            defer { loadingSessions.remove(id) }
            let result = try? await sendRequest(
                method : method,
                params : .object([
                    "sessionId" : .string(id),
                    "cwd"       : .string(cwd),
                    "mcpServers": .array(mcpServers.filter(\.isEnabled).map { $0.acpJSONValue() }),
                ]),
                timeout: requestTimeout
            )
            if let result {
                let sessionID = result["sessionId"]?.stringValue ?? id
                noteOptions(in: result, of: sessionID)
                try await begin(in: result["modes"], of: sessionID)
                knownRemoteSessionIDs.insert(sessionID)
                return OpenedSession(id: sessionID, remembers: true)
            }
        }
        return OpenedSession(id: try await newSession(cwd: cwd, mcpServers: mcpServers), remembers: false)
    }

    private func begin(in modes: JSONValue?, of sessionID: String) async throws(ACPError) {
        let told = PermissionModes(acp: modes)
        permissionModesBySession[sessionID] = told
        guard let startingMode, modes?["currentModeId"]?.stringValue != startingMode,
              modes?["availableModes"]?.arrayValue?.contains(where: { $0["id"]?.stringValue == startingMode }) == true else {
            return
        }
        try await setMode(startingMode, in: sessionID)
        permissionModesBySession[sessionID] = told.map { PermissionModes(offered: $0.offered, initial: startingMode) }
    }

    private func setMode(_ mode: String, in sessionID: String) async throws(ACPError) {
        _ = try await sendRequest(
            method : "session/set_mode",
            params : .object(["sessionId": .string(sessionID), "modeId": .string(mode)]),
            timeout: requestTimeout
        )
    }

    /// How this agent goes on from `origin`, or nil when it can only begin anew.
    private func reopening(_ origin: SessionOrigin) -> (method: String, sessionID: String)? {
        guard case .ready(_, let can) = state else { return nil }

        return switch origin {
        case .resume(let id) where can.resumeSession: ("session/resume", id)
        case .resume(let id) where can.loadSession:   ("session/load", id)
        case .fork(let id) where can.forkSession:     ("session/fork", id)
        default:                                      nil
        }
    }

    func sessionOptions(sessionID: String) async -> ACPSessionOptions {
        var options = advertisedOptionsBySession[sessionID] ?? .providerDefault
        options.permissionModes = permissionModesBySession[sessionID]
        return options
    }

    /// Sets what differs from what the session has. An agent that offers no choice keeps its own.
    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ACPError) {
        guard state.isReady else {
            throw .processNotRunning
        }

        if let mode = try (permissionModesBySession[sessionID] ?? .none).change(to: selection.permissionMode) {
            try await setMode(mode, in: sessionID)
        }
        permissionModesBySession[sessionID]?.choose(selection.permissionMode)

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

    func steer(
        sessionID: String,
        blocks   : [ACPContentBlock]
    ) async -> Bool {
        guard case .ready(_, let can) = state, can.steering, turns[sessionID] != nil else { return false }

        let prompt: JSONValue = .array(blocks.map { $0.jsonValue() })
        if steersByPrompting {
            let (verdicts, verdict) = AsyncStream<Bool>.makeStream()
            let id = UUID()
            // At once, so that a cancel that comes next does not overtake it.
            let answer = Task.immediate {
                do {
                    return try await sendRequest(
                        method: "session/prompt",
                        params: .object(["sessionId": .string(sessionID), "prompt": prompt])
                    )
                } catch {
                    // Refused, as it is while the agent waits for an approval.
                    followUps[sessionID]?.removeAll { $0.id == id }
                    verdict.yield(false)
                    throw error
                }
            }
            followUps[sessionID, default: []].append(FollowUp(id: id, answer: answer, isTaken: verdict))
            // In a task of its own, as the one that asks may be cancelled while the agent still takes it.
            return await Task { await verdicts.first { _ in true } }.value ?? false
        }
        let result = try? await sendRequest(
            method : "_session/steering",
            params : .object([
                "sessionId": .string(sessionID),
                "prompt"   : prompt,
                "_meta"    : .object(["steering": .object(["idleBehavior": .string("promptRequired")])]),
            ]),
            timeout: requestTimeout
        )
        return result?["outcome"]?.stringValue == "injected"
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
        turns[sessionID] = UUID()
        defer {
            turns[sessionID] = nil
            withdrawQuestions(in: sessionID)
            for left in followUps.removeValue(forKey: sessionID) ?? [] { left.isTaken.yield(false) }
        }
        var result = try await sendRequest(
            method: "session/prompt",
            params: params
        )
        // The turn is over once the last thing said in it was answered.
        while followUps[sessionID]?.isEmpty == false, let next = followUps[sessionID]?.removeFirst() {
            next.isTaken.yield(true)
            do {
                result = try await next.answer.value
            } catch {
                throw error as? ACPError ?? .cancelled
            }
        }
        if let spent = result["usage"] {
            usageBySession[sessionID, default: TurnUsage()].takeTokens(acpUsage: spent)
        }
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
        withdrawQuestions(in: sessionID)
        // An agent that is only beginning the turn may miss it, and would work on unseen.
        guard let turn = turns[sessionID] else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            guard turns[sessionID] == turn else { return }
            try? await sendNotification(method: "session/cancel", params: params)
        }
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
                let canSignIn = offersSignIn || error["data"]?["authMethods"]?.arrayValue?.isEmpty == false
                let isSignedOut = code == ACPError.authRequired && canSignIn
                answer.yield(.failure(isSignedOut ? .signInRequired(provider) : .rpcError(code: code, message: detail)))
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
        } else if method == "$/cancel_request", let requestID = ACPRequestID(params["requestId"]) {
            asking[requestID]?.task.cancel()
        }
    }

    private func handleSessionUpdate(_ params: JSONValue) {
        guard let sessionID = params["sessionId"]?.stringValue,
              let update = params["update"] else { return }

        let kind = update["sessionUpdate"]?.stringValue
            ?? update["type"]?.stringValue
            ?? ""
        if kind == "available_commands_update" {
            // Of the session as it is now, also while it is loaded.
            let commands = AgentCommand.list(in: update["availableCommands"])
            updatesYield.yield(.commandsOffered(sessionID: sessionID, commands: commands))
            return
        }
        guard !loadingSessions.contains(sessionID) else { return }

        switch kind {
        case "agent_message_chunk", "agent_message":
            if let text = Self.extractText(from: update) {
                let messageID = update["messageId"]?.stringValue
                if let last = lastMessageIDs[sessionID], last != messageID {
                    updatesYield.yield(.agentMessageEnded(sessionID: sessionID))
                }
                lastMessageIDs[sessionID] = messageID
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
            let entries = update["entries"]?.arrayValue?.compactMap(PlanStep.init(json:)) ?? []
            if !entries.isEmpty {
                updatesYield.yield(
                    .plan(
                        sessionID: sessionID,
                        entries  : entries
                    )
                )
            }

        case "usage_update":
            var usage = TurnUsage(acpUpdate: update)
            if let cost = usage.cost { updatesYield.yield(.costUpdated(sessionID: sessionID, cost)) }
            usage.cost = usage.cost ?? usageBySession[sessionID]?.cost
            usageBySession[sessionID] = usage
            if let tokens = usage.contextTokens {
                updatesYield.yield(.contextUpdated(sessionID: sessionID, tokens: tokens, window: usage.contextWindow))
            }

        case "config_option_update", "current_model_update":
            let known = advertisedOptionsBySession[sessionID]?.modelID
            noteOptions(in: update, of: sessionID)
            // CoCo only sets the model between two turns, so this is the agent's own doing.
            if turns[sessionID] != nil, let known, let model = advertisedOptionsBySession[sessionID]?.modelID, model != known {
                updatesYield.yield(.notice(sessionID: sessionID, .modelChanged(from: known, to: model)))
            }

        case "current_mode_update":
            if let mode = update["currentModeId"]?.stringValue { permissionModesBySession[sessionID]?.move(to: mode) }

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
                let task = Task { [weak self] in
                    let optionID = await handler.chooseOption(for: request)
                    try? await self?.respondToPermission(
                        requestID: id,
                        optionID : optionID
                    )
                    await self?.forgetQuestion(id)
                }
                asking[id] = (sessionID, task)
            }
            return
        }

        if method == "elicitation/create", params["mode"]?.stringValue ?? "form" == "form" {
            let sessionID = params["sessionId"]?.stringValue ?? ""
            // Beside the reading, which goes on meanwhile.
            let task = Task { [weak self, permissionHandler, provider] in
                var result: JSONValue = .object(["action": .string("cancel")])
                if let permissionHandler, let form = ACPElicitationForm(params) {
                    result = await form.result(asking: permissionHandler, in: sessionID, of: provider)
                }
                // Also when it was withdrawn: JSON-RPC wants an answer to every request.
                try? await self?.sendJSON(.object(["jsonrpc": .string("2.0"), "id": id.jsonValue, "result": result]))
                await self?.forgetQuestion(id)
            }
            asking[id] = (sessionID, task)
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

    /// Takes back what was asked in `sessionID`, or everywhere, so that no card stays which nobody waits for.
    private func withdrawQuestions(in sessionID: String? = nil) {
        for question in asking.values where sessionID == nil || question.sessionID == sessionID {
            question.task.cancel()
        }
    }

    /// Called once the answer is on its way, so what is said from then on comes after it.
    private func forgetQuestion(_ id: ACPRequestID) {
        guard let sessionID = asking.removeValue(forKey: id)?.sessionID, turns[sessionID] != nil,
              !asking.values.contains(where: { $0.sessionID == sessionID }) else { return }

        updatesYield.yield(.questionsSettled(sessionID: sessionID))
    }

    private func handleTransportClosed(generation: Int) {
        guard generation == transportGeneration else { return }
        withdrawQuestions()
        failAllPending(with: .processNotRunning)
        optionIDsBySession.removeAll()
        lastMessageIDs.removeAll()
        advertisedOptionsBySession.removeAll()
        permissionModesBySession.removeAll()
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
}
