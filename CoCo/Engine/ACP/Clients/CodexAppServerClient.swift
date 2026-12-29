#if os(macOS)
import Foundation

/// Speaks to `codex app-server`: one process holds every chat, each a thread of its own.
actor CodexAppServerClient: ProviderClientProtocol {

    private struct Thread {

        var selection: ModelSelection?
        /// The turn under way. What Codex says of any other is late, and not told.
        var turnID   : String?
        /// Stopped before Codex named the turn, without which it cannot be told.
        var isStopped = false
        var end      : AsyncStream<Result<String, ProviderError>>.Continuation?
        var usage    : TurnUsage?
        /// What the thread had read and written when the turn began.
        var before   : TurnUsage?
        /// What it is doing, by item: a request to change files names its item, and not the files.
        var calls    : [String: ProviderToolCallUpdate] = [:]
        /// What its commands under way printed, by item, and the items of which some was not told yet.
        var printed  : [String: LiveOutput] = [:]
        var untold   : Set<String> = []
    }

    /// Between two looks at what a command prints, which can come in thousands of pieces a second.
    private static let outputInterval = Duration.milliseconds(100)

    let provider: ModelProvider
    let updates : AsyncStream<ProviderSessionUpdate>

    private let updatesYield     : AsyncStream<ProviderSessionUpdate>.Continuation
    private let peer             : JSONRPCPeer
    private let permissionHandler: (any ProviderPermissionHandling)?
    /// The server its threads talk to; nil is the one Codex is set up for.
    private let modelProvider    : CodexModelProvider?

    private var state  : ProviderConnectionState = .disconnected
    private var threads: [String: Thread] = [:]
    /// All that each thread read and wrote so far. Told right after a thread is picked up again, too.
    private var totals : [String: TurnUsage] = [:]
    private var models : [ModelInfo] = []
    /// Codex tells it when it changes, and then may tell a part.
    private var limits : ProviderLimits?
    /// MCP servers that did not start, by thread and name, until the next turn tells of them: they start before one,
    /// and some before their thread has an answer. Under no thread are those of them all.
    private var failedServers: [String: [String: AgentNotice]] = [:]
    /// The values of the servers' variables and headers, which are to be in no notice.
    private var secrets      : Set<String> = []

    init(
        provider         : ModelProvider = .codex,
        transport        : any ACPTransport,
        permissionHandler: (any ProviderPermissionHandling)? = nil,
        modelProvider    : CodexModelProvider? = nil
    ) {
        self.provider          = provider
        self.peer              = JSONRPCPeer(transport: transport)
        self.permissionHandler = permissionHandler
        self.modelProvider     = modelProvider
        (updates, updatesYield) = AsyncStream.makeStream()
    }

    // MARK: - Connection

    func connectionState() async -> ProviderConnectionState {
        state
    }

    func connect() async throws(ProviderError) {
        if state.isReady { return }

        setState(.starting)
        do throws(ProviderError) {
            try await peer.start { [weak self] in await self?.handle($0) }
            try await peer.ask("initialize", [
                "clientInfo"  : .object(["name": .string("coco"), "title": .string("CoCo"), "version": .string("0.1.0")]),
                // `thread/backgroundTerminals/clean` is behind it, without which a stopped command runs on.
                "capabilities": .object(["experimentalApi": .bool(true)]),
            ])
            try await peer.tell("initialized")
            // Signed out, a turn would try five times before it says so. Another server has a key of its own.
            if modelProvider == nil, let answer = try? await peer.ask("account/read"),
               answer["requiresOpenaiAuth"]?.boolValue == true, answer["account"]?.objectValue == nil {
                throw .signInRequired(provider)
            }
            models = Self.models(in: try await peer.ask("model/list"))
        } catch {
            // Told first, as stopping ends the updates.
            setState(.failed(reason: error.localizedDescription))
            await peer.stop()
            throw error
        }
        setState(
            .ready(
                agentName   : "Codex",
                capabilities: ProviderCapabilities(
                    resumeSession  : true,
                    forkSession    : true,
                    imageInput     : true,
                    embeddedText   : true,
                    supportsMCPHTTP: true,
                    steering       : true
                )
            )
        )
    }

    func disconnect() async {
        await peer.stop()
        setState(.disconnected)
        updatesYield.finish()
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
        secrets.formUnion(mcpServers.flatMap(\.secretValues))
        var config: [String: JSONValue] = ["mcp_servers": Self.servers(mcpServers)]
        if let modelProvider {
            config["model_providers"] = .object([CodexModelProvider.id: modelProvider.json])
        }
        var settings: [String: JSONValue] = [
            "cwd"              : .string(cwd),
            "approvalPolicy"   : .string(PermissionModes.codex.initial),
            "approvalsReviewer": .string("user"),
            "sandbox"          : .string("workspace-write"),
            "config"           : .object(config),
        ]
        if modelProvider != nil { settings["modelProvider"] = .string(CodexModelProvider.id) }
        let known: (method: String, id: String)? = switch origin {
        case .new:            nil
        case .resume(let id): ("thread/resume", id)
        case .fork(let id):   ("thread/fork", id)
        }
        if let known,
           let answer = try? await peer.ask(known.method, settings.merging(["threadId": .string(known.id)]) { $1 }),
           let id = answer["thread"]?["id"]?.stringValue {
            threads[id] = Thread()
            return OpenedSession(id: id, remembers: true)
        }
        let answer = try await peer.ask("thread/start", settings)
        guard let id = answer["thread"]?["id"]?.stringValue else {
            throw .invalidResponse("Missing thread in thread/start result")
        }
        threads[id] = Thread()
        return OpenedSession(id: id, remembers: false)
    }

    func sessionOptions(sessionID: String) async -> ProviderSessionOptions {
        ProviderSessionOptions(
            modelID                 : threads[sessionID]?.selection?.model,
            availableModels         : models,
            advertisesDynamicOptions: true,
            permissionModes         : .codex
        )
    }

    /// Goes with the next turn, which is where Codex takes it.
    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ProviderError) {
        guard threads[sessionID] != nil else { throw .processNotRunning }
        // Refused here, before anything runs under another policy.
        _ = try PermissionModes.codex.change(to: selection.permissionMode)

        threads[sessionID]?.selection = selection
    }

    func remoteSessionID(for sessionID: String) async -> String? {
        threads[sessionID].map { _ in sessionID }
    }

    func lastTurnUsage(for sessionID: String) async -> TurnUsage? {
        threads[sessionID]?.usage
    }

    // MARK: - Turns

    @discardableResult
    func prompt(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async throws(ProviderError) -> String {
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
        guard let thread = threads[sessionID] else { throw .processNotRunning }
        // Stopped before it began: that `cancel` found no turn to end.
        guard !Task.isCancelled else { return "cancelled" }

        // Ready before the question: a turn can be over by the time its beginning is told.
        let (ends, end) = AsyncStream<Result<String, ProviderError>>.makeStream()
        threads[sessionID]?.end       = end
        threads[sessionID]?.usage     = nil
        threads[sessionID]?.calls     = [:]
        threads[sessionID]?.printed   = [:]
        threads[sessionID]?.isStopped = false
        defer {
            threads[sessionID]?.end    = nil
            threads[sessionID]?.turnID = nil
        }
        var params: [String: JSONValue] = ["threadId": .string(sessionID), "input": Self.input(blocks)]
        // Always, as Codex keeps the one of the turn before.
        params["approvalPolicy"] = .string(thread.selection?.permissionMode ?? PermissionModes.codex.initial)
        if let model = thread.selection?.model, !model.isEmpty { params["model"] = .string(model) }
        let known = models.first { $0.id == thread.selection?.model }
        if let effort = thread.selection?.acceptedEffort(offered: known?.efforts ?? []), known?.efforts.contains(effort) != false {
            params["effort"] = .string(effort.rawValue)
        }
        for key in [sessionID, ""] {
            for notice in (failedServers.removeValue(forKey: key) ?? [:]).values.sorted(by: { $0.key < $1.key }) {
                updatesYield.yield(.notice(sessionID: sessionID, notice))
            }
        }
        try await peer.ask("turn/start", params)
        // In a task of its own: only Codex ends its turn, not the cancelling of the one who waits for it.
        guard let result = await Task(operation: { await ends.first { _ in true } }).value else {
            throw .processNotRunning
        }
        return try result.get()
    }

    func steer(
        sessionID: String,
        blocks   : [ProviderContentBlock]
    ) async -> Bool {
        guard let turnID = threads[sessionID]?.turnID else { return false }

        // Refused when that turn is over by now.
        let answer = try? await peer.ask("turn/steer", [
            "threadId"      : .string(sessionID),
            "expectedTurnId": .string(turnID),
            "input"         : Self.input(blocks),
        ])
        return answer != nil
    }

    func cancel(sessionID: String) async throws(ProviderError) {
        guard threads[sessionID]?.end != nil else { return }
        guard let turnID = threads[sessionID]?.turnID else {
            threads[sessionID]?.isStopped = true
            return
        }

        try await peer.ask("turn/interrupt", ["threadId": .string(sessionID), "turnId": .string(turnID)])
        // The command it was running goes on without it.
        try await peer.ask("thread/backgroundTerminals/clean", ["threadId": .string(sessionID)])
    }

    // MARK: - What Codex says

    private func handle(_ message: JSONRPCPeer.Message?) async {
        guard let message else {
            for thread in threads.values { thread.end?.finish() }
            if state.isReady { setState(.disconnected) }
            updatesYield.finish()
            return
        }
        let params = message.params
        let id     = params["threadId"]?.stringValue ?? ""
        if message.method == "thread/tokenUsage/updated" { totals[id] = Self.usage(params["tokenUsage"]?["total"]) }
        if message.method == "account/rateLimits/updated" {
            guard let news = ProviderLimits(codexResult: params) else { return }

            let known = news.merged(with: limits)
            limits = known
            updatesYield.yield(.limitsUpdated(known))
            return
        }
        if message.method == "mcpServer/startupStatus/updated" { return noteServer(params, of: id) }
        guard let thread = threads[id] else {
            return await peer.refuse(message)
        }
        if message.method == "turn/started", thread.end != nil {
            threads[id]?.turnID = params["turn"]?["id"]?.stringValue
            threads[id]?.before = totals[id]
            if thread.isStopped { Task { try? await cancel(sessionID: id) } }
            return
        }
        guard let turnID = params["turnId"]?.stringValue ?? params["turn"]?["id"]?.stringValue, turnID == thread.turnID else {
            return await peer.refuse(message)
        }

        switch message.method {
        case "item/agentMessage/delta":
            if let text = params["delta"]?.stringValue { updatesYield.yield(.agentMessageChunk(sessionID: id, text: text)) }
        case "item/reasoning/summaryTextDelta":
            if let text = params["delta"]?.stringValue { updatesYield.yield(.agentThoughtChunk(sessionID: id, text: text)) }
        case "item/reasoning/summaryPartAdded" where (params["summaryIndex"]?.intValue ?? 0) > 0:
            updatesYield.yield(.agentThoughtChunk(sessionID: id, text: "\n\n"))
        case "item/started", "item/completed":
            guard let item = params["item"] else { return }
            let isOver = message.method == "item/completed"
            switch item["type"]?.stringValue {
            case "agentMessage":
                if isOver { updatesYield.yield(.agentMessageEnded(sessionID: id)) }
            case "contextCompaction":
                if isOver { updatesYield.yield(.contextCompacted(sessionID: id)) }
            default:
                guard let call = Self.call(item, isOver: isOver) else { return }
                threads[id]?.calls[call.toolCallID] = isOver ? nil : call
                if isOver { threads[id]?.printed[call.toolCallID] = nil }
                updatesYield.yield(.toolCallUpdate(sessionID: id, update: call))
            }
        case "item/commandExecution/outputDelta":
            guard let itemID = params["itemId"]?.stringValue, let text = params["delta"]?.stringValue, thread.calls[itemID] != nil else { return }
            threads[id]?.printed[itemID, default: LiveOutput()].append(text)
            tellOutput(of: itemID, in: id)
        case "turn/plan/updated":
            let steps = (params["plan"]?.arrayValue ?? []).compactMap(PlanStep.init(json:))
            if !steps.isEmpty { updatesYield.yield(.plan(sessionID: id, entries: steps)) }
        // One that is not tried again ends the turn, which tells it.
        case "error" where params["willRetry"]?.boolValue == true:
            let reason = params["error"]?["message"]?.stringValue ?? "the request failed"
            updatesYield.yield(.notice(sessionID: id, .retrying(reason)))
        case "model/rerouted":
            guard let old = params["fromModel"]?.stringValue, let new = params["toModel"]?.stringValue else { return }
            updatesYield.yield(.notice(sessionID: id, .modelChanged(from: old, to: new)))
        case "thread/tokenUsage/updated":
            // Each request of the turn has a `last` of its own: the turn is what the total grew by.
            guard var usage = totals[id]?.since(thread.before),
                  let tokens = params["tokenUsage"]?["last"]?["totalTokens"]?.intValue else { return }
            usage.contextTokens = tokens
            usage.contextWindow = params["tokenUsage"]?["modelContextWindow"]?.intValue
            usage.limits        = limits
            threads[id]?.usage  = usage
            updatesYield.yield(.contextUpdated(sessionID: id, tokens: tokens, window: usage.contextWindow))
        case "turn/completed":
            let turn = params["turn"]
            let result: Result<String, ProviderError> = switch turn?["status"]?.stringValue {
            case "interrupted": .success("cancelled")
            case "failed" where turn?["error"]?["codexErrorInfo"]?.stringValue == "unauthorized":
                .failure(.signInRequired(provider))
            case "failed":      .failure(.rpcError(code: ProviderError.toolFailure, message: turn?["error"]?["message"]?.stringValue ?? "Codex turn failed."))
            default:            .success("end_turn")
            }
            thread.end?.yield(result)
        case "item/commandExecution/requestApproval":
            let command = params["command"]?.stringValue
            let host    = params["networkApprovalContext"]?["host"]?.stringValue
            askPermission(message, for: ProviderToolCallUpdate(
                toolCallID: params["itemId"]?.stringValue ?? "",
                title     : host.map { "Connect to \($0)" } ?? command ?? "Run a command",
                kind      : .execute,
                command   : command,
                directory : params["cwd"]?.stringValue
            ), in: id)
        case "item/fileChange/requestApproval":
            let itemID = params["itemId"]?.stringValue ?? ""
            let call   = thread.calls[itemID] ?? ProviderToolCallUpdate(toolCallID: itemID, title: "Change files", kind: .edit)
            askPermission(message, for: call, in: id)
        // How Codex asks before a tool of an MCP server that does not say it only reads.
        case "mcpServer/elicitation/request" where params["_meta"]?["codex_approval_kind"]?.stringValue == "mcp_tool_call":
            askPermission(message, for: Self.mcpCall(params), in: id, answer: Self.mcpAnswer)
        default:
            await peer.refuse(message)
        }
    }

    private func noteServer(_ params: JSONValue, of thread: String) {
        guard let name = params["name"]?.stringValue else { return }
        guard params["status"]?.stringValue == "failed" else {
            // Trying again it may have come up after all.
            failedServers[thread]?[name] = nil
            return
        }

        let notice = AgentNotice.serverFailed(name, reason: params["error"]?.stringValue, hiding: Array(secrets))
        if threads[thread]?.end != nil {
            updatesYield.yield(.notice(sessionID: thread, notice))
        } else {
            failedServers[thread, default: [:]][name] = notice
        }
    }

    /// Tells the end of what the command printed, in a moment and with all that comes until then.
    private func tellOutput(of itemID: String, in id: String) {
        guard threads[id]?.untold.insert(itemID).inserted == true else { return }

        Task {
            try? await Task.sleep(for: Self.outputInterval)
            threads[id]?.untold.remove(itemID)
            // Over by now, it told the whole itself.
            guard let output = threads[id]?.printed[itemID] else { return }

            updatesYield.yield(.toolCallUpdate(
                sessionID: id,
                update   : ProviderToolCallUpdate(toolCallID: itemID, status: .inProgress, output: output.tail)
            ))
        }
    }

    /// Asked beside the reading, which goes on meanwhile.
    private func askPermission(
        _ message   : JSONRPCPeer.Message,
        for call    : ProviderToolCallUpdate,
        in sessionID: String,
        answer      : @escaping @Sendable (String) -> JSONValue = { .object(["decision": .string($0)]) }
    ) {
        guard let requestID = message.id else { return }

        let request = ProviderPermissionRequest(
            requestID: requestID,
            sessionID: sessionID,
            toolCall : call,
            options  : [
                ProviderPermissionOption(optionID: "accept", name: "Allow", kind: .allowOnce),
                ProviderPermissionOption(optionID: "acceptForSession", name: "Allow for this chat", kind: .allowAlways),
                ProviderPermissionOption(optionID: "decline", name: "Deny", kind: .rejectOnce),
            ],
            provider : provider
        )
        updatesYield.yield(.permissionRequested(request))
        Task { [peer, permissionHandler] in
            let choice = await permissionHandler?.chooseOption(for: request)
            await peer.answer(requestID, with: answer(choice ?? "decline"))
        }
    }

    // MARK: - Shapes

    private static func call(_ item: JSONValue, isOver: Bool) -> ProviderToolCallUpdate? {
        guard let id = item["id"]?.stringValue else { return nil }

        let status: ProviderToolCallUpdate.Status = switch item["status"]?.stringValue {
        case "failed", "declined": .failed
        default:                   isOver ? .completed : .inProgress
        }
        switch item["type"]?.stringValue {
        case "commandExecution":
            return ProviderToolCallUpdate(
                toolCallID: id,
                title     : item["command"]?.stringValue,
                kind      : .execute,
                status    : status,
                output    : item["aggregatedOutput"]?.stringValue,
                exitCode  : item["exitCode"]?.intValue
            )
        case "fileChange":
            let changes    = item["changes"]?.arrayValue ?? []
            let paths      = changes.compactMap { $0["path"]?.stringValue }
            let isDeletion = !changes.isEmpty && changes.allSatisfy { $0["kind"]?["type"]?.stringValue == "delete" }
            return ProviderToolCallUpdate(
                toolCallID: id,
                title     : paths.joined(separator: ", "),
                kind      : isDeletion ? .delete : .edit,
                status    : status,
                locations : paths,
                diff      : ToolDiff.patch(codexChanges: changes)
            )
        case "mcpToolCall":
            return ProviderToolCallUpdate(
                toolCallID: id,
                title     : item["tool"]?.stringValue,
                kind      : .other,
                status    : status,
                output    : item["error"]?["message"]?.stringValue
            )
        default:
            return nil
        }
    }

    /// The tool, and what it is given: all there is to decide on.
    private static func mcpCall(_ params: JSONValue) -> ProviderToolCallUpdate {
        let server    = params["serverName"]?.stringValue ?? "MCP"
        let tool      = params["_meta"]?["tool_name"]?.stringValue ?? "tool"
        let input     = params["_meta"]?["tool_params"]?.objectValue ?? [:]
        let encoder   = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let arguments = input.isEmpty ? nil : (try? encoder.encode(input)).map { String(decoding: $0, as: UTF8.self) }
        return ProviderToolCallUpdate(
            toolCallID: "",
            title     : ["\(server): \(tool)", arguments].compactMap(\.self).joined(separator: " "),
            kind      : .other
        )
    }

    private static func mcpAnswer(_ choice: String) -> JSONValue {
        switch choice {
        case "accept":           .object(["action": .string("accept"), "content": .object([:])])
        case "acceptForSession": .object([
            "action" : .string("accept"),
            "content": .object([:]),
            "_meta"  : .object(["persist": .string("session")]),
        ])
        default:                 .object(["action": .string("decline")])
        }
    }

    private static func usage(_ total: JSONValue?) -> TurnUsage {
        let cached = total?["cachedInputTokens"]?.intValue
        return TurnUsage(
            inputTokens : total?["inputTokens"]?.intValue.map { max(0, $0 - (cached ?? 0)) },
            cachedTokens: cached,
            outputTokens: total?["outputTokens"]?.intValue
        )
    }

    private static func input(_ blocks: [ProviderContentBlock]) -> JSONValue {
        .array(blocks.compactMap { block in
            if case .image(let data, let mimeType) = block {
                return .object(["type": .string("image"), "url": .string("data:\(mimeType);base64,\(data)")])
            }
            return block.plainText.map { .object(["type": .string("text"), "text": .string($0)]) }
        })
    }

    private static func servers(_ servers: [MCPServerConfig]) -> JSONValue {
        .object(
            servers.filter(\.isEnabled).reduce(into: [:]) { known, server in
                // Codex leaves out, without a word, a server whose name has anything else in it.
                var name = server.name.replacing(/[^A-Za-z0-9_-]/, with: "_")
                while known[name] != nil { name += "_" }
                known[name] = switch server.transport {
                case .stdio(let command, let args, let env):
                    .object([
                        "command": .string(command),
                        "args"   : .array(args.map(JSONValue.string)),
                        "env"    : .object(env.mapValues(JSONValue.string)),
                    ])
                case .http(let url, let headers), .sse(let url, let headers):
                    .object(["url": .string(url.absoluteString), "http_headers": .object(headers.mapValues(JSONValue.string))])
                }
            }
        )
    }

    private static func models(in list: JSONValue) -> [ModelInfo] {
        (list["data"]?.arrayValue ?? []).compactMap { model in
            guard let id = model["model"]?.stringValue else { return nil }

            return ModelInfo(
                id           : id,
                title        : model["displayName"]?.stringValue,
                efforts      : (model["supportedReasoningEfforts"]?.arrayValue ?? []).compactMap {
                    $0["reasoningEffort"]?.stringValue.flatMap(ReasoningEffort.init(rawValue:))
                },
                defaultEffort: model["defaultReasoningEffort"]?.stringValue.flatMap(ReasoningEffort.init(rawValue:))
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
