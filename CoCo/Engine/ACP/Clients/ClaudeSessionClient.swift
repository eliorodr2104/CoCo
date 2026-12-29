#if os(macOS)
import Foundation

/// Speaks to `claude` over its two-way `stream-json`: one process for each chat, which stays for the next turn.
actor ClaudeSessionClient: ProviderClientProtocol {

    private typealias Answer = AsyncStream<Result<JSONValue, ProviderError>>.Continuation

    private struct Chat {

        let cwd        : String
        let mcpServers : [MCPServerConfig]
        /// The session Claude keeps on disk. After `/clear` it is another one.
        var remoteID   : String
        /// What its next process starts from. Claude has nothing to resume before it read a first message.
        var origin     : SessionOrigin
        /// Gone while the chat is idle for long: the next turn starts another, which resumes it.
        var process    : (any ACPTransport)?
        /// Counts them: one that was put away may still be ending while the next already works.
        var launches   = 0
        var applied    : ModelSelection?
        /// Those of its process, which always begins in the first.
        var modes      = PermissionModes.claude
        var lastUsed   = ContinuousClock.now
        /// The messages Claude did not deal with yet. The turn is over when none is left.
        var outstanding: Set<String> = []
        /// Claude read one of them, so a result will come.
        var hasBegun   = false
        /// Words of the message under way came. What Claude did not get from a model, as `/cost`, only comes whole.
        var hasStreamed = false
        /// The kind of error Claude named in the turn under way.
        var failure    : String?
        var end        : Answer?
        var result     : JSONValue?
        var usage      : TurnUsage?
        var calls      : [String: ProviderToolCallUpdate] = [:]
        /// What the person attached, which Claude may read without asking.
        var attached   : [String] = []
        /// The MCP servers that did not start, with the reason, and the ones the chat was told of.
        var missing    : [String: JSONValue] = [:]
        var toldMissing: Set<String> = []
    }

    /// The most processes kept for idle chats: each takes about 300 MB.
    private static let idleLimit = 2

    let provider: ModelProvider
    let updates : AsyncStream<ProviderSessionUpdate>

    private let updatesYield     : AsyncStream<ProviderSessionUpdate>.Continuation
    private let executable       : String
    private let permissionHandler: (any ProviderPermissionHandling)?
    private let makeTransport    : @Sendable (_ arguments: [String], _ directory: String) -> any ACPTransport

    private var state   : ProviderConnectionState = .disconnected
    private var chats   : [String: Chat] = [:]
    private var waiting : [String: Answer] = [:]
    /// What Claude asked the person and still waits for, by chat and request.
    private var asking  : [String: Task<Void, Never>] = [:]
    /// Processes being started, shared by the turns that need the same one meanwhile.
    private var starting: [String: Task<Result<Void, ProviderError>, Never>] = [:]
    private var models  : [ModelInfo] = []
    /// Claude tells it when it changes, not in every turn.
    private var limits  : ProviderLimits?

    init(
        provider         : ModelProvider = .claudeCode,
        executable       : String,
        permissionHandler: (any ProviderPermissionHandling)? = nil,
        makeTransport    : @escaping @Sendable (_ arguments: [String], _ directory: String) -> any ACPTransport
    ) {
        self.provider          = provider
        self.executable        = executable
        self.permissionHandler = permissionHandler
        self.makeTransport     = makeTransport
        (updates, updatesYield) = AsyncStream.makeStream()
    }

    // MARK: - Connection

    func connectionState() async -> ProviderConnectionState {
        state
    }

    /// Nothing runs yet: a process belongs to a chat and its folder.
    func connect() async throws(ProviderError) {
        guard StdioACPTransport.resolveExecutable(executable) != nil else {
            let error = ProviderError.executableNotFound(executable)
            setState(.failed(reason: error.localizedDescription))
            throw error
        }
        setState(
            .ready(
                agentName   : "Claude Code",
                capabilities: ProviderCapabilities(
                    resumeSession  : true,
                    forkSession    : true,
                    imageInput     : true,
                    embeddedText   : true,
                    pdfInput       : true,
                    supportsMCPHTTP: true,
                    supportsMCPSSE : true,
                    steering       : true
                )
            )
        )
    }

    func disconnect() async {
        let left = Array(chats.values)
        chats.removeAll()
        setState(.disconnected)
        updatesYield.finish()
        // Nobody else ends what still waits here.
        for answer in waiting.values { answer.yield(.failure(.cancelled)) }
        for question in asking.values { question.cancel() }
        for chat in left { chat.end?.yield(.failure(.cancelled)) }
        // Side by side: the app may be quitting, and a slow one must not keep the others running.
        await withTaskGroup { group in
            for case let process? in left.map(\.process) { group.addTask { await process.stop() } }
        }
    }

    // MARK: - Sessions

    func newSession(
        cwd       : String,
        mcpServers: [MCPServerConfig]
    ) async throws(ProviderError) -> String {
        try await openSession(cwd: cwd, mcpServers: mcpServers, from: .new).id
    }

    func openSession(
        cwd        : String,
        mcpServers : [MCPServerConfig],
        from origin: SessionOrigin
    ) async throws(ProviderError) -> OpenedSession {
        guard state.isReady else { throw .processNotRunning }

        let id      = if case .resume(let known) = origin { known } else { UUID().uuidString.lowercased() }
        let earlier = chats[id]
        var chat    = Chat(cwd: cwd, mcpServers: mcpServers, remoteID: id, origin: origin)
        chat.launches = earlier?.launches ?? 0
        chats[id]     = chat
        // Two processes must not write to one session, and nobody would end the first.
        earlier?.end?.yield(.failure(.cancelled))
        await earlier?.process?.stop()
        do throws(ProviderError) {
            try await wake(id)
            return OpenedSession(id: id, remembers: origin != .new)
        } catch {
            await chats.removeValue(forKey: id)?.process?.stop()
            // Signed out, it has not looked for the session at all.
            if case .signInRequired = error { throw error }
            guard origin != .new else { throw error }

            return try await openSession(cwd: cwd, mcpServers: mcpServers, from: .new)
        }
    }

    func sessionOptions(sessionID: String) async -> ProviderSessionOptions {
        ProviderSessionOptions(
            modelID                 : chats[sessionID]?.applied?.model,
            availableModels         : models,
            advertisesDynamicOptions: true,
            permissionModes         : chats[sessionID]?.modes ?? .claude
        )
    }

    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ProviderError) {
        try await wake(sessionID)
        if let mode = try (chats[sessionID]?.modes ?? .claude).change(to: selection.permissionMode) {
            try await ask(sessionID, ["subtype": .string("set_permission_mode"), "mode": .string(mode)])
        }
        chats[sessionID]?.modes.choose(selection.permissionMode)
        let applied = chats[sessionID]?.applied
        if selection.model != applied?.model {
            try await ask(sessionID, ["subtype": .string("set_model"), "model": .string(selection.model.isEmpty ? "default" : selection.model)])
        }
        let offered = models.first { $0.id == (selection.model.isEmpty ? "default" : selection.model) }?.efforts ?? []
        if let effort = selection.acceptedEffort(offered: offered), effort != applied?.effort {
            let settings: JSONValue = .object(["effortLevel": .string(effort.rawValue)])
            try await ask(sessionID, ["subtype": .string("apply_flag_settings"), "settings": settings])
        }
        chats[sessionID]?.applied = selection
    }

    func remoteSessionID(for sessionID: String) async -> String? {
        chats[sessionID]?.remoteID
    }

    func lastTurnUsage(for sessionID: String) async -> TurnUsage? {
        chats[sessionID]?.usage
    }

    // MARK: - Processes

    private func wake(_ id: String) async throws(ProviderError) {
        guard chats[id] != nil else { throw .processNotRunning }

        chats[id]?.lastUsed = .now
        if let start = starting[id] { return try await start.value.get() }
        guard chats[id]?.process == nil else { return }

        let start = Task { () async -> Result<Void, ProviderError> in
            do throws(ProviderError) {
                return .success(try await launch(id))
            } catch {
                // Half started, it must not be taken for one that is ready.
                let process = chats[id]?.process
                chats[id]?.process = nil
                await process?.stop()
                return .failure(error)
            }
        }
        starting[id] = start
        defer { starting[id] = nil }
        try await start.value.get()
    }

    private func launch(_ id: String) async throws(ProviderError) {
        guard let chat = chats[id] else { throw .processNotRunning }

        var arguments = [
            "--print", "--verbose",
            "--input-format=stream-json", "--output-format=stream-json", "--include-partial-messages",
            "--permission-prompt-tool=stdio",
            // Whatever the settings of the person or of the project say: CoCo has cards to ask with.
            "--permission-mode", PermissionModes.claude.initial,
        ]
        // Without the tool Claude asks in its own words, where nobody is there to answer a card.
        if permissionHandler == nil { arguments.append("--disallowedTools=AskUserQuestion") }
        switch chat.origin {
        case .new:             arguments += ["--session-id", id]
        case .resume(let id):  arguments += ["--resume", id]
        case .fork(let other): arguments += ["--resume", other, "--fork-session", "--session-id", id]
        }
        let process = makeTransport(arguments, chat.cwd)
        try await process.start()
        guard chats[id] != nil else {
            // Disconnected meanwhile, when there was no process to stop yet.
            await process.stop()
            throw .cancelled
        }
        let number = chat.launches + 1
        chats[id]?.process  = process
        chats[id]?.launches = number
        chats[id]?.applied  = nil
        chats[id]?.modes    = .claude
        let lines = process.incomingLines
        Task { [weak self] in
            for await line in lines { await self?.handle(line, from: number, in: id) }
            await self?.processEnded(number, in: id, saying: await process.recentDiagnostics())
        }
        let greeting = try await ask(id, ["subtype": .string("initialize")])
        // It starts all the same, and only fails the first message.
        guard !Self.isSignedOut(greeting) else { throw .signInRequired(provider) }

        models = Self.models(in: greeting)
        if let commands = greeting["commands"] {
            updatesYield.yield(.commandsOffered(sessionID: id, commands: AgentCommand.list(in: commands)))
        }
        if !chat.mcpServers.isEmpty {
            // Claude gives up on one that does not answer by itself, after 30 seconds or what `MCP_TIMEOUT` says.
            let answer = try await ask(
                id,
                ["subtype": .string("mcp_set_servers"), "servers": Self.servers(chat.mcpServers)],
                within: .seconds(600)
            )
            chats[id]?.missing = answer["errors"]?.objectValue ?? [:]
        }
        rest()
    }

    private func processEnded(_ number: Int, in id: String, saying diagnostics: String) {
        guard chats[id]?.launches == number else { return }

        let failure: ProviderError = diagnostics.isEmpty ? .processNotRunning : .transportFailed(diagnostics)
        chats[id]?.process = nil
        chats[id]?.end?.yield(.failure(failure))
        chats[id]?.end = nil
        // Only this chat's questions wait on it.
        for (key, answer) in waiting where key.hasPrefix("\(id)/") { answer.yield(.failure(failure)) }
    }

    /// Ends the processes of the chats that were idle the longest. They go on where they were with the next message.
    private func rest() {
        let idle = chats
            .filter { id, chat in chat.process != nil && chat.end == nil && !waiting.keys.contains { $0.hasPrefix("\(id)/") } }
            .sorted { $0.value.lastUsed > $1.value.lastUsed }
        for (id, chat) in idle.dropFirst(Self.idleLimit) {
            chats[id]?.process = nil
            if let process = chat.process { Task { await process.stop() } }
        }
    }

    // MARK: - Turns

    @discardableResult
    func prompt(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async throws(ProviderError) -> String {
        defer { rest() }
        do throws(ProviderError) {
            let reason = try await answer(sessionID: sessionID, blocks: blocks)
            updatesYield.yield(.turnCompleted(sessionID: sessionID, stopReason: reason))
            return reason
        } catch {
            updatesYield.yield(.turnCompleted(sessionID: sessionID, stopReason: "error"))
            throw error
        }
    }

    private func answer(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async throws(ProviderError) -> String {
        let selection = chats[sessionID]?.applied
        try await wake(sessionID)
        if let selection, chats[sessionID]?.applied == nil {
            // The process that was told of it is gone.
            try await configureSession(sessionID: sessionID, selection: selection)
        }
        // Stopped before there was a turn to interrupt.
        guard !Task.isCancelled else { return "cancelled" }

        let (ends, end) = AsyncStream<Result<JSONValue, ProviderError>>.makeStream()
        chats[sessionID]?.end      = end
        chats[sessionID]?.result   = nil
        chats[sessionID]?.hasBegun = false
        chats[sessionID]?.usage    = nil
        chats[sessionID]?.failure  = nil
        defer {
            chats[sessionID]?.end      = nil
            chats[sessionID]?.lastUsed = .now
            chats[sessionID]?.outstanding.removeAll()
            for (key, question) in asking where key.hasPrefix("\(sessionID)/") { question.cancel() }
        }
        tellMissingServers(in: sessionID)
        try await say(blocks, in: sessionID)
        // In a task of its own: only Claude ends its turn, not the cancelling of the one who waits for it.
        guard let outcome = await Task(operation: { await ends.first { _ in true } }).value else {
            throw .processNotRunning
        }
        let result = try outcome.get()
        if result["terminal_reason"]?.stringValue?.hasPrefix("aborted") == true { return "cancelled" }
        if result["is_error"]?.boolValue == true {
            let reason = result["result"]?.stringValue ?? result["errors"]?.arrayValue?.first?.stringValue
            if chats[sessionID]?.failure == "authentication_failed" || reason?.hasPrefix("Not logged in") == true {
                throw .signInRequired(provider)
            }
            throw .rpcError(code: ProviderError.toolFailure, message: reason ?? "Claude returned an error.")
        }
        return result["stop_reason"]?.stringValue ?? "end_turn"
    }

    private func tellMissingServers(in id: String) {
        let secrets = chats[id]?.mcpServers.flatMap(\.secretValues) ?? []
        for (name, reason) in chats[id]?.missing ?? [:] where chats[id]?.toldMissing.insert(name).inserted == true {
            updatesYield.yield(.notice(sessionID: id, .serverFailed(name, reason: reason.stringValue, hiding: secrets)))
        }
    }

    /// The servers of the person's own settings, which Claude tells of as each turn begins.
    private func noteServers(_ greeting: JSONValue, in id: String) {
        for server in greeting["mcp_server_errors"]?.arrayValue ?? [] {
            if let name = server["name"]?.stringValue { chats[id]?.missing[name] = server["message"] ?? .null }
        }
        for server in greeting["mcp_servers"]?.arrayValue ?? [] where server["status"]?.stringValue == "failed" {
            if let name = server["name"]?.stringValue, chats[id]?.missing[name] == nil { chats[id]?.missing[name] = .null }
        }
        if chats[id]?.end != nil { tellMissingServers(in: id) }
    }

    /// What Claude says went wrong with a request that it sends again.
    private static func reason(ofRetry json: JSONValue) -> String {
        switch json["error"]?.stringValue {
        case "rate_limit":   "too many requests"
        case "overloaded":   "overloaded"
        case "server_error": "server error"
        default:             json["error_status"]?.intValue.map { "HTTP \($0)" } ?? "no answer"
        }
    }

    /// Read at the next step of the turn, or right after its last words: `prompt` waits for both.
    func steer(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async -> Bool {
        guard chats[sessionID]?.end != nil else { return false }

        return (try? await say(blocks, in: sessionID)) != nil
    }

    private func say(_ blocks: [ProviderContentBlock], in id: String) async throws(ProviderError) {
        let message = UUID().uuidString.lowercased()
        chats[id]?.outstanding.insert(message)
        for case .resourceLink(let uri, _, _) in blocks { chats[id]?.attached.append(Self.realPath(ProviderContentBlock.path(uri))) }
        do throws(ProviderError) {
            try await send(
                [
                    "type"    : .string("user"),
                    "uuid"    : .string(message),
                    "priority": .string("next"),
                    "message" : .object(["role": .string("user"), "content": .array(blocks.compactMap(Self.content))]),
                ],
                to: id
            )
        } catch {
            // Claude never got it, so the turn must not wait for it.
            chats[id]?.outstanding.remove(message)
            endIfOver(id)
            throw error
        }
    }

    func cancel(sessionID: String) async throws(ProviderError) {
        guard chats[sessionID]?.end != nil else { return }

        try await ask(sessionID, ["subtype": .string("interrupt"), "cancel_queued": .bool(true)])
    }

    // MARK: - Lines

    @discardableResult
    private func ask(
        _ id        : String,
        _ request   : [String: JSONValue],
        within limit: Duration = .seconds(20)
    ) async throws(ProviderError) -> JSONValue {
        let key = "\(id)/\(UUID().uuidString)"
        let (answers, answer) = AsyncStream<Result<JSONValue, ProviderError>>.makeStream()
        waiting[key] = answer
        defer { waiting[key] = nil }
        let timer = Task {
            try await Task.sleep(for: limit)
            answer.yield(.failure(.timeout(method: request["subtype"]?.stringValue ?? "")))
        }
        defer { timer.cancel() }

        try await send(["type": .string("control_request"), "request_id": .string(key), "request": .object(request)], to: id)
        guard let result = await Task(operation: { await answers.first { _ in true } }).value else { throw .processNotRunning }

        return try result.get()
    }

    private func send(_ fields: [String: JSONValue], to id: String) async throws(ProviderError) {
        guard let process = chats[id]?.process else { throw .processNotRunning }

        let data: Data
        do {
            data = try JSONEncoder().encode(JSONValue.object(fields))
        } catch {
            throw .encodingFailed(error.localizedDescription)
        }
        try await process.sendLine(data)
    }

    private func handle(_ line: Data, from number: Int, in id: String) {
        // One that was put away has nothing more to say.
        guard chats[id]?.launches == number, let json = try? JSONDecoder().decode(JSONValue.self, from: line) else { return }

        switch json["type"]?.stringValue {
        case "control_response":
            let response = json["response"]
            guard let answer = response?["request_id"]?.stringValue.flatMap({ waiting[$0] }) else { return }
            if response?["subtype"]?.stringValue == "error" {
                answer.yield(.failure(.rpcError(code: ProviderError.toolFailure, message: response?["error"]?.stringValue ?? "Claude refused.")))
            } else {
                answer.yield(.success(response?["response"] ?? .null))
            }

        case "control_request":
            decide(json, in: id)

        case "control_cancel_request":
            // Claude waits for this answer no more.
            if let requestID = json["request_id"]?.stringValue { asking["\(id)/\(requestID)"]?.cancel() }

        case "stream_event" where json["parent_tool_use_id"]?.stringValue == nil:
            let delta = json["event"]?["delta"]
            if let text = delta?["text"]?.stringValue, !text.isEmpty {
                chats[id]?.hasStreamed = true
                updatesYield.yield(.agentMessageChunk(sessionID: id, text: text))
            }
            // Empty when the model keeps its thoughts to itself.
            if let text = delta?["thinking"]?.stringValue, !text.isEmpty { updatesYield.yield(.agentThoughtChunk(sessionID: id, text: text)) }

        case "assistant":
            if json["parent_tool_use_id"]?.stringValue == nil { chats[id]?.failure = json["error"]?.stringValue }
            if let tokens = TurnUsage(claudeMessage: json)?.contextTokens {
                updatesYield.yield(.contextUpdated(sessionID: id, tokens: tokens, window: nil))
            }
            for item in json["message"]?["content"]?.arrayValue ?? [] {
                switch item["type"]?.stringValue {
                case "text" where json["parent_tool_use_id"]?.stringValue == nil:
                    // An error is told by the result too.
                    if chats[id]?.hasStreamed == false, json["error"]?.stringValue == nil, let text = item["text"]?.stringValue {
                        updatesYield.yield(.agentMessageChunk(sessionID: id, text: text))
                    }
                    chats[id]?.hasStreamed = false
                    updatesYield.yield(.agentMessageEnded(sessionID: id))
                case "thinking" where json["parent_tool_use_id"]?.stringValue == nil && item["thinking"]?.stringValue?.isEmpty == false:
                    // The next thought is a paragraph of its own.
                    updatesYield.yield(.agentThoughtChunk(sessionID: id, text: "\n\n"))
                case "tool_use":
                    guard let callID = item["id"]?.stringValue else { continue }
                    let call = Self.call(callID, name: item["name"]?.stringValue ?? "Tool", input: item["input"], status: .inProgress)
                    chats[id]?.calls[callID] = call
                    updatesYield.yield(.toolCall(sessionID: id, update: call))
                default:
                    break
                }
            }

        case "user":
            let results = (json["message"]?["content"]?.arrayValue ?? []).filter { $0["type"]?.stringValue == "tool_result" }
            // It does not say which of several it is about.
            let diff    = results.count == 1 ? ToolDiff.patch(claudeResult: json["tool_use_result"]) : nil
            for item in results {
                guard let callID = item["tool_use_id"]?.stringValue else { continue }
                let update = ProviderToolCallUpdate(
                    toolCallID: callID,
                    status    : item["is_error"]?.boolValue == true ? .failed : .completed,
                    output    : ProviderToolCallUpdate.text(of: item["content"]),
                    diff      : diff
                )
                updatesYield.yield(.toolCallUpdate(sessionID: id, update: update.merged(into: chats[id]?.calls.removeValue(forKey: callID))))
            }

        case "system" where json["subtype"]?.stringValue == "compact_boundary":
            updatesYield.yield(.contextCompacted(sessionID: id))

        case "system" where json["subtype"]?.stringValue == "status":
            // Also when Claude leaves a mode by itself, as once its plan was approved.
            if let mode = json["permissionMode"]?.stringValue { chats[id]?.modes.move(to: mode) }

        case "system" where json["subtype"]?.stringValue == "init":
            noteServers(json, in: id)

        case "system" where json["subtype"]?.stringValue == "api_retry":
            updatesYield.yield(.notice(
                sessionID: id,
                .retrying(Self.reason(ofRetry: json), attempt: json["attempt"]?.intValue, of: json["max_retries"]?.intValue)
            ))

        // Not that of a subagent, after which the chat goes on with its own.
        case "system" where json["subtype"]?.stringValue == "model_refusal_fallback" && json["scope"]?.stringValue != "local":
            if let old = json["original_model"]?.stringValue, let new = json["fallback_model"]?.stringValue {
                updatesYield.yield(.notice(sessionID: id, .modelChanged(from: old, to: new)))
            }

        case "rate_limit_event":
            if let news = ProviderLimits(claudeEvent: json) {
                let known = news.merged(with: limits)
                limits = known
                updatesYield.yield(.limitsUpdated(known))
            }
            if json["rate_limit_info"]?["status"]?.stringValue == "rejected" {
                let reset = json["rate_limit_info"]?["resetsAt"]?.doubleValue.map(Date.init(timeIntervalSince1970:))
                updatesYield.yield(.notice(sessionID: id, .limitReached(resetsAt: reset)))
            }

        case "command_lifecycle":
            guard let message = json["command_uuid"]?.stringValue else { return }
            switch json["state"]?.stringValue {
            case "started":
                chats[id]?.hasBegun = true
                if let session = chats[id]?.remoteID { chats[id]?.origin = .resume(session) }
            case "completed", "cancelled":
                chats[id]?.outstanding.remove(message)
                endIfOver(id)
            default:
                break
            }

        case "result":
            chats[id]?.result = json
            if let session = json["session_id"]?.stringValue {
                chats[id]?.remoteID = session
                chats[id]?.origin   = .resume(session)
            }
            // What came in with the last words is answered in a second go, which has a result of its own.
            var usage    = TurnUsage(claudeResult: json).after(chats[id]?.usage)
            usage.limits = limits
            chats[id]?.usage = usage
            if let cost = usage.cost { updatesYield.yield(.costUpdated(sessionID: id, cost)) }
            endIfOver(id)

        default:
            break
        }
    }

    private func endIfOver(_ id: String) {
        guard let chat = chats[id], chat.outstanding.isEmpty else { return }

        if let result = chat.result {
            chat.end?.yield(.success(result))
        } else if !chat.hasBegun {
            // Taken back before Claude read it, which it tells no result of.
            chat.end?.yield(.success(.object(["terminal_reason": .string("aborted_queued")])))
        } else {
            return
        }
        // Nothing more is taken into it, also before `prompt` gets to return.
        chats[id]?.end = nil
    }

    // MARK: - Questions

    /// Answered beside the reading, which goes on meanwhile.
    private func decide(_ json: JSONValue, in id: String) {
        guard let requestID = json["request_id"]?.stringValue, let request = json["request"] else { return }

        let input = request["input"] ?? .object([:])
        let name  = request["tool_name"]?.stringValue ?? "Tool"
        let call  = Self.call(request["tool_use_id"]?.stringValue ?? requestID, name: name, input: input, status: .pending)
        // Claude proposes to take every edit from now on also when it asks for a command.
        let suggestions = (request["permission_suggestions"]?.arrayValue ?? []).filter { suggestion in
            suggestion["type"]?.stringValue != "setMode" || call.kind == .edit && suggestion["mode"]?.stringValue == "acceptEdits"
        }
        let takesEdits  = suggestions.contains { $0["type"]?.stringValue == "setMode" }
        let key         = "\(id)/\(requestID)"
        asking[key] = Task {
            defer { asking[key] = nil }
            guard request["subtype"]?.stringValue == "can_use_tool" else {
                let refusal: JSONValue = .object([
                    "subtype": .string("error"), "request_id": .string(requestID), "error": .string("CoCo does not support this request."),
                ])
                try? await send(["type": .string("control_response"), "response": refusal], to: id)
                return
            }
            var answer: [String: JSONValue] = ["behavior": .string("deny"), "message": .string("The person said no.")]
            if name == "AskUserQuestion" {
                if let answers = await answers(to: input, in: id) {
                    answer = ["behavior": .string("allow"), "updatedInput": answers]
                } else {
                    answer["message"] = .string("The person skipped the question.")
                }
            } else if name == "Read", isAttached(input["file_path"]?.stringValue, in: id) {
                answer = ["behavior": .string("allow"), "updatedInput": input]
            } else {
                var options = [ProviderPermissionOption(optionID: "once", name: "Allow", kind: .allowOnce)]
                if !suggestions.isEmpty {
                    let scope = takesEdits ? "Allow all edits in this chat" : "Allow for this chat"
                    options.append(ProviderPermissionOption(optionID: "always", name: scope, kind: .allowAlways))
                }
                options.append(ProviderPermissionOption(optionID: "no", name: "Deny", kind: .rejectOnce))
                let asked = ProviderPermissionRequest(
                    requestID: .string(requestID),
                    sessionID: id,
                    toolCall : call,
                    options  : options,
                    provider : provider
                )
                updatesYield.yield(.permissionRequested(asked))
                let choice = await permissionHandler?.chooseOption(for: asked)
                if choice == "once" || choice == "always" { answer = ["behavior": .string("allow"), "updatedInput": input] }
                // For this chat only: what Claude proposes may be meant for the settings on disk.
                if choice == "always" { answer["updatedPermissions"] = .array(suggestions.map(Self.forSession)) }
            }
            guard !Task.isCancelled else { return }

            let response: JSONValue = .object([
                "subtype": .string("success"), "request_id": .string(requestID), "response": .object(answer),
            ])
            try? await send(["type": .string("control_response"), "response": response], to: id)
        }
    }

    private func isAttached(_ path: String?, in id: String) -> Bool {
        guard let path = path.map(Self.realPath) else { return false }

        return chats[id]?.attached.contains { path == $0 || path.hasPrefix($0 + "/") } == true
    }

    /// Where `path` really leads, so that a link in an attached folder opens nothing beside it.
    private static func realPath(_ path: String) -> String {
        URL(filePath: path).resolvingSymlinksInPath().path
    }

    private func answers(to input: JSONValue, in id: String) async -> JSONValue? {
        var answers: [String: JSONValue] = [:]
        for question in input["questions"]?.arrayValue ?? [] {
            guard let prompt = question["question"]?.stringValue else { continue }
            let card = AgentInteraction(
                kind: .question(
                    prompt                 : prompt,
                    detail                 : question["header"]?.stringValue,
                    options                : (question["options"]?.arrayValue ?? []).compactMap { option in
                        option["label"]?.stringValue.map { .init(id: $0, label: $0, detail: option["description"]?.stringValue) }
                    },
                    allowsMultipleSelection: question["multiSelect"]?.boolValue ?? false,
                    allowsOther            : true
                )
            )
            guard case .answered(_, let labels, let other) = await permissionHandler?.answer(card, in: id, of: provider) else { return nil }
            answers[prompt] = .string((labels + [other].compactMap(\.self)).joined(separator: ", "))
        }
        guard case .object(var fields) = input else { return nil }

        fields["answers"] = .object(answers)
        return .object(fields)
    }

    private static func forSession(_ suggestion: JSONValue) -> JSONValue {
        guard case .object(var fields) = suggestion else { return suggestion }

        fields["destination"] = .string("session")
        return .object(fields)
    }

    // MARK: - Shapes

    private static func call(
        _ id  : String,
        name  : String,
        input : JSONValue?,
        status: ProviderToolCallUpdate.Status
    ) -> ProviderToolCallUpdate {
        let path    = (input?["file_path"] ?? input?["notebook_path"] ?? input?["path"])?.stringValue
        let command = input?["command"]?.stringValue
        let kind: ProviderToolCallUpdate.Kind = switch name {
        case "Read", "Glob", "Grep":          .read
        case "Edit", "Write", "NotebookEdit": .edit
        case "Bash":                          .execute
        default:                              .other
        }
        return ProviderToolCallUpdate(
            toolCallID: id,
            // A tool from an MCP server can have a `command` too, and is not to pass for Bash.
            title     : kind == .other ? name : command ?? input?["pattern"]?.stringValue ?? path ?? name,
            kind      : kind,
            status    : status,
            locations : [path].compactMap(\.self),
            command   : command,
            address   : input?["url"]?.stringValue
        )
    }

    private static func content(_ block: ProviderContentBlock) -> JSONValue? {
        switch block {
        case .image(let data, let mimeType):
            .object(["type": .string("image"), "source": source(data, mimeType)])
        case .resource(_, let name, let mimeType, .blob(let data)):
            .object(["type": .string("document"), "title": .string(name), "source": source(data, mimeType)])
        case .text, .resource, .resourceLink:
            block.plainText.map { .object(["type": .string("text"), "text": .string($0)]) }
        }
    }

    private static func source(_ data: String, _ mimeType: String) -> JSONValue {
        .object(["type": .string("base64"), "media_type": .string(mimeType), "data": .string(data)])
    }

    private static func servers(_ servers: [MCPServerConfig]) -> JSONValue {
        .object(
            servers.filter(\.isEnabled).reduce(into: [:]) { known, server in
                known[server.name] = switch server.transport {
                case .stdio(let command, let args, let env):
                    .object([
                        "command": .string(command),
                        "args"   : .array(args.map(JSONValue.string)),
                        "env"    : .object(env.mapValues(JSONValue.string)),
                    ])
                case .http(let url, let headers):
                    .object(["type": .string("http"), "url": .string(url.absoluteString), "headers": .object(headers.mapValues(JSONValue.string))])
                case .sse(let url, let headers):
                    .object(["type": .string("sse"), "url": .string(url.absoluteString), "headers": .object(headers.mapValues(JSONValue.string))])
                }
            }
        )
    }

    /// `tokenSource` is "none" for whoever pays with an API key too, whose source is then told beside it.
    private static func isSignedOut(_ greeting: JSONValue) -> Bool {
        let account = greeting["account"]
        return account?["tokenSource"]?.stringValue == "none" && account?["apiKeySource"]?.stringValue ?? "none" == "none"
    }

    private static func models(in greeting: JSONValue) -> [ModelInfo] {
        (greeting["models"]?.arrayValue ?? []).compactMap { model in
            guard let id = model["value"]?.stringValue else { return nil }

            return ModelInfo(
                id     : id,
                title  : model["displayName"]?.stringValue,
                efforts: (model["supportedEffortLevels"]?.arrayValue ?? []).compactMap { $0.stringValue.flatMap(ReasoningEffort.init(rawValue:)) }
            )
        }
    }

    private func setState(_ next: ProviderConnectionState) {
        guard state != next else { return }

        state = next
        updatesYield.yield(.connectionStateChanged(provider: provider, state: next))
    }
}
#endif
