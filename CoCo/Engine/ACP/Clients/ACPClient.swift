import Foundation

/// ACP client managing handshake, sessions, MCP server injection, streaming updates, and agent-initiated permission
/// requests over a `JSONRPCPeer`.
actor ACPClient: ProviderClientProtocol {

    /// More words for the turn under way, sent as a prompt of their own.
    private struct FollowUp {

        let id     : UUID
        let answer : Task<JSONValue, any Error>
        /// Told once: the agent took it when it answers the prompt before it.
        let isTaken: AsyncStream<Bool>.Continuation
    }

    let provider: ModelProvider
    let updates : AsyncStream<ProviderSessionUpdate>

    private let peer             : JSONRPCPeer
    private let permissionHandler: (any ProviderPermissionHandling)?
    private let diagnostics      : ProviderDiagnosticsStore?
    private let clientName       : String
    private let clientVersion    : String
    private let requestTimeout   : Duration
    /// The agent takes a second prompt as more words for the first, which it then answers at once.
    private let steersByPrompting: Bool
    /// The mode a session begins in where the agent has it, as some begin in one that asks for no approval.
    private let startingMode     : String?
    private let updatesYield     : AsyncStream<ProviderSessionUpdate>.Continuation

    private var state                     : ProviderConnectionState = .disconnected
    private var transportGeneration       : Int = 0
    private var advertisedOptionsBySession: [String: ProviderSessionOptions] = [:]
    private var permissionModesBySession  : [String: PermissionModes] = [:]
    /// What each agent calls the two options CoCo sets.
    private var optionIDsBySession        : [String: (model: String?, effort: String?)] = [:]
    /// Told as a session opens, and of the same models in each. Nil but for Antigravity.
    private var modelVariants             : AntigravityModelVariants?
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
    private var callsBySession            : [String: [String: ProviderToolCallUpdate]] = [:]
    /// What the agent asked the person and still waits for.
    private var asking                    : [ACPRequestID: (sessionID: String, task: Task<Void, Never>)] = [:]

    init(
        provider         : ModelProvider,
        transport        : any ACPTransport,
        permissionHandler: (any ProviderPermissionHandling)? = nil,
        diagnostics      : ProviderDiagnosticsStore? = nil,
        clientName       : String = "CoCo",
        clientVersion    : String = "0.1.0",
        requestTimeout   : Duration = .seconds(20),
        steersByPrompting: Bool = false,
        startingMode     : String? = nil
    ) {
        self.provider          = provider
        self.peer              = JSONRPCPeer(transport: transport) { error in
            // An agent may name its ways to sign in only as it refuses.
            let isSignedOut = error["code"]?.intValue == ProviderError.authRequired
                && error["data"]?["authMethods"]?.arrayValue?.isEmpty == false
            return isSignedOut ? .signInRequired(provider) : nil
        }
        self.permissionHandler = permissionHandler
        self.diagnostics       = diagnostics
        self.clientName        = clientName
        self.clientVersion     = clientVersion
        self.requestTimeout    = requestTimeout
        self.steersByPrompting = steersByPrompting
        self.startingMode      = startingMode

        var capturedContinuation: AsyncStream<ProviderSessionUpdate>.Continuation?
        self.updates = AsyncStream<ProviderSessionUpdate> { continuation in
            capturedContinuation = continuation
        }
        guard let continuation = capturedContinuation else {
            preconditionFailure("AsyncStream builder must run synchronously")
        }
        self.updatesYield = continuation
    }

    func connectionState() async -> ProviderConnectionState {
        state
    }

    func connect() async throws(ProviderError) {
        if state.isReady { return }

        setState(.starting)
        transportGeneration += 1
        let generation = transportGeneration
        do {
            try await peer.start { [weak self] size in
                await self?.noteUnreadable(size, generation: generation)
            } onMessage: { [weak self] message in
                await self?.handle(message, generation: generation)
            }
        } catch {
            setState(.failed(reason: error.localizedDescription))
            throw error
        }

        setState(.initializing)
        do {
            // Advertise only implemented client capabilities. Told of `elicitation`, an agent asks its questions with a
            // form, which somebody has to be there to answer.
            let abilities: [String: JSONValue] = permissionHandler == nil ? [:] : ["elicitation": .object(["form": .object([:])])]
            let params: [String: JSONValue] = [
                "protocolVersion"   : .number(Double(ACPProtocolVersion.current)),
                "clientCapabilities": .object(abilities),
                "clientInfo": .object([
                    "name"   : .string(clientName),
                    "version": .string(clientVersion),
                ]),
            ]
            let started = ContinuousClock.now
            let result = try await sendRequest(
                method : "initialize",
                params : params,
                timeout: requestTimeout
            )
            if let serverVersion = result["protocolVersion"]?.intValue,
               serverVersion > ACPProtocolVersion.current {
                throw ProviderError.invalidResponse(
                    "Unsupported ACP protocol version \(serverVersion) (client supports \(ACPProtocolVersion.current))."
                )
            }
            var capabilities = ProviderCapabilities(json: result["agentCapabilities"])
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
        } catch let error as ProviderError {
            transportGeneration += 1
            await peer.stop()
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
            let wrapped = ProviderError.transportFailed(error.localizedDescription)
            transportGeneration += 1
            await peer.stop()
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
        withdrawQuestions()
        optionIDsBySession.removeAll()
        lastMessageIDs.removeAll()
        advertisedOptionsBySession.removeAll()
        permissionModesBySession.removeAll()
        knownRemoteSessionIDs.removeAll()
        usageBySession.removeAll()
        callsBySession.removeAll()
        await peer.stop(failing: .cancelled)
        setState(.disconnected)
        updatesYield.finish()
    }

    func newSession(
        cwd       : String,
        mcpServers: [MCPServerConfig]
    ) async throws(ProviderError) -> String {
        guard state.isReady else {
            throw .processNotRunning
        }
        let enabledServers = mcpServers
            .filter(\.isEnabled)
            .map { $0.acpJSONValue() }
        let params: [String: JSONValue] = [
            "cwd"       : .string(cwd),
            "mcpServers": .array(enabledServers),
        ]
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
    ) async throws(ProviderError) -> OpenedSession {
        if let (method, id) = reopening(origin) {
            // Only the one picked up: a turn may be under way in the one a fork leaves behind.
            if case .resume = origin { loadingSessions.insert(id) }
            defer { loadingSessions.remove(id) }
            let result = try? await sendRequest(
                method : method,
                params : [
                    "sessionId" : .string(id),
                    "cwd"       : .string(cwd),
                    "mcpServers": .array(mcpServers.filter(\.isEnabled).map { $0.acpJSONValue() }),
                ],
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

    private func begin(in modes: JSONValue?, of sessionID: String) async throws(ProviderError) {
        let told = PermissionModes(acp: modes)
        permissionModesBySession[sessionID] = told
        guard let startingMode, modes?["currentModeId"]?.stringValue != startingMode,
              modes?["availableModes"]?.arrayValue?.contains(where: { $0["id"]?.stringValue == startingMode }) == true else {
            return
        }
        try await setMode(startingMode, in: sessionID)
        permissionModesBySession[sessionID] = told.map { PermissionModes(offered: $0.offered, initial: startingMode) }
    }

    private func setMode(_ mode: String, in sessionID: String) async throws(ProviderError) {
        _ = try await sendRequest(
            method : "session/set_mode",
            params : ["sessionId": .string(sessionID), "modeId": .string(mode)],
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

    func sessionOptions(sessionID: String) async -> ProviderSessionOptions {
        var options = advertisedOptionsBySession[sessionID] ?? .providerDefault
        options.permissionModes = permissionModesBySession[sessionID]
        return options
    }

    /// Sets what differs from what the session has. An agent that offers no choice keeps its own.
    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ProviderError) {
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
                    params : ["sessionId": .string(sessionID), "modelId": .string(model)],
                    timeout: requestTimeout
                )
                noteOptions(in: .object(["modelId": .string(model)]), of: sessionID)
            }
        }
        // After the model, as each has levels of its own.
        let updated = advertisedOptionsBySession[sessionID] ?? .providerDefault
        let used    = model.isEmpty ? updated.modelID : model
        let offered = updated.availableModels.first { $0.id == used }?.efforts ?? updated.availableModels.flatMap(\.efforts)
        if let option = optionIDsBySession[sessionID]?.effort,
           selection.effort != updated.reasoningEffort,
           offered.contains(selection.effort) {
            try await setOption(option, to: selection.effort.rawValue, in: sessionID)
        }
    }

    private func setOption(
        _ option    : String,
        to value    : String,
        in sessionID: String
    ) async throws(ProviderError) {
        let result = try await sendRequest(
            method : "session/set_config_option",
            params : [
                "sessionId": .string(sessionID),
                "configId" : .string(option),
                "value"    : .string(value),
            ],
            timeout: requestTimeout
        )
        noteOptions(in: result, of: sessionID)
    }

    /// Keeps the options `message` tells of. `configOptions` comes first: what the older `models` says beside it goes
    /// by other names, which Antigravity's efforts are read from.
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
            if provider == .antigravity { modelVariants = AntigravityModelVariants(message["models"]) ?? modelVariants }
            message = .object(["configOptions": .array(options)])
        }
        if let parsed = Self.parseSessionOptions(
            from                    : message,
            advertisesDynamicOptions: true,
            fallback                : advertisedOptionsBySession[sessionID],
            variants                : modelVariants
        ) {
            advertisedOptionsBySession[sessionID] = parsed
        }
    }

    func steer(
        sessionID: String,
        blocks   : [ProviderContentBlock]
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
                        params: ["sessionId": .string(sessionID), "prompt": prompt]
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
            params : [
                "sessionId": .string(sessionID),
                "prompt"   : prompt,
                "_meta"    : .object(["steering": .object(["idleBehavior": .string("promptRequired")])]),
            ],
            timeout: requestTimeout
        )
        return result?["outcome"]?.stringValue == "injected"
    }

    @discardableResult
    func prompt(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async throws(ProviderError) -> String {
        do throws(ProviderError) {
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
        blocks   : [ProviderContentBlock]
    ) async throws(ProviderError) -> String {
        guard state.isReady else {
            throw .processNotRunning
        }
        let params: [String: JSONValue] = [
            "sessionId": .string(sessionID),
            "prompt"   : .array(blocks.map { $0.jsonValue() }),
        ]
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
                throw error as? ProviderError ?? .cancelled
            }
        }
        if let spent = result["usage"] {
            usageBySession[sessionID, default: TurnUsage()].takeTokens(acpUsage: spent)
        }
        return result["stopReason"]?.stringValue ?? "end_turn"
    }

    func cancel(sessionID: String) async throws(ProviderError) {
        let params: [String: JSONValue] = ["sessionId": .string(sessionID)]
        try await peer.tell("session/cancel", params)
        withdrawQuestions(in: sessionID)
        // An agent that is only beginning the turn may miss it, and would work on unseen.
        guard let turn = turns[sessionID] else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            guard turns[sessionID] == turn else { return }
            try? await peer.tell("session/cancel", params)
        }
    }

    private func respondToPermission(
        requestID: ACPRequestID,
        optionID : String?
    ) async {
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
        await peer.answer(requestID, with: .object(["outcome": outcome]))
    }

    // MARK: - Messages

    /// Without a `timeout` it takes as long as the agent does. Nothing is waited for before it is sent: what is said
    /// first leaves first, so a cancel never overtakes its prompt.
    private func sendRequest(
        method : String,
        params : [String: JSONValue],
        timeout: Duration? = nil
    ) async throws(ProviderError) -> JSONValue {
        do throws(ProviderError) {
            return try await peer.ask(method, params, within: timeout) { id in
                await recordDiagnostic(
                    phase        : method == "initialize" ? .initialize : .request,
                    direction    : .outgoing,
                    kind         : method,
                    correlationID: String(id),
                    outcome      : "sent"
                )
            }
        } catch .rpcError(ProviderError.authRequired, _) where offersSignIn {
            throw .signInRequired(provider)
        }
    }

    private func setState(_ next: ProviderConnectionState) {
        guard state != next else { return }
        state = next
        updatesYield.yield(
            .connectionStateChanged(
                provider: provider,
                state   : next
            )
        )
    }

    private func noteUnreadable(
        _ size    : Int,
        generation: Int
    ) async {
        guard generation == transportGeneration else { return }
        await recordDiagnostic(
            phase    : .transport,
            direction: .incoming,
            kind     : "unreadable line (\(size) bytes)",
            outcome  : "skipped",
            withheld : true
        )
    }

    /// What the agent says by itself, or nil when it is gone. Of a connection that was given up nothing counts.
    private func handle(
        _ message : JSONRPCPeer.Message?,
        generation: Int
    ) {
        guard generation == transportGeneration else { return }
        guard let message else { return handleTransportClosed() }

        if let id = message.id {
            handleAgentRequest(message, id: id)
        } else if message.method == "session/update" {
            handleSessionUpdate(message.params)
        } else if message.method == "$/cancel_request", let requestID = ACPRequestID(message.params["requestId"]) {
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
            if let toolCall = ProviderToolCallUpdate(json: update) {
                note(toolCall, in: sessionID)
                updatesYield.yield(
                    .toolCall(
                        sessionID: sessionID,
                        update   : toolCall
                    )
                )
            }

        case "tool_call_update":
            if let toolCall = ProviderToolCallUpdate(json: update) {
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
    private func note(_ update: ProviderToolCallUpdate, in sessionID: String) -> ProviderToolCallUpdate {
        let call    = update.merged(into: callsBySession[sessionID]?[update.toolCallID])
        let isEnded = call.status == .completed || call.status == .failed
        callsBySession[sessionID, default: [:]][call.toolCallID] = isEnded ? nil : call
        return call
    }

    private func handleAgentRequest(
        _ message: JSONRPCPeer.Message,
        id       : ACPRequestID
    ) {
        let params = message.params
        if message.method == "session/request_permission" {
            let sessionID = params["sessionId"]?.stringValue ?? ""
            let toolCall  = params["toolCall"].flatMap(ProviderToolCallUpdate.init(json:)).map { note($0, in: sessionID) }
            let options   = params["options"]?.arrayValue?.compactMap(ProviderPermissionOption.init(json:)) ?? []
            let request   = ProviderPermissionRequest(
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
                    await self?.respondToPermission(
                        requestID: id,
                        optionID : optionID
                    )
                    await self?.forgetQuestion(id)
                }
                asking[id] = (sessionID, task)
            }
            return
        }

        if message.method == "elicitation/create", params["mode"]?.stringValue ?? "form" == "form" {
            let sessionID = params["sessionId"]?.stringValue ?? ""
            // Beside the reading, which goes on meanwhile.
            let task = Task { [weak self, peer, permissionHandler, provider] in
                var result: JSONValue = .object(["action": .string("cancel")])
                if let permissionHandler, let form = ACPElicitationForm(params) {
                    result = await form.result(asking: permissionHandler, in: sessionID, of: provider)
                }
                // Also when it was withdrawn: JSON-RPC wants an answer to every request.
                await peer.answer(id, with: result)
                await self?.forgetQuestion(id)
            }
            asking[id] = (sessionID, task)
            return
        }

        // Beside the reading too, as the agent may not take it at once.
        Task { [peer] in await peer.refuse(message) }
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

    private func handleTransportClosed() {
        withdrawQuestions()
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
        phase        : ProviderDiagnosticEvent.Phase,
        direction    : ProviderDiagnosticEvent.Direction,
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
            ProviderDiagnosticEvent(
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
