#if os(macOS)
import Foundation

/// Adapts the local `claude` CLI (`--print --output-format=stream-json --verbose`) to
/// `ACPClientProtocol` so CoCo can run real Claude Code turns without requiring a separate wrapper.
actor ClaudeCLIClient: ACPClientProtocol {

    private struct SessionConfig: Sendable {
        let cwd       : String
        let mcpServers: [MCPServerConfig]
        var remoteID  : String?
        var selection : ModelSelection?
        /// The servers it said it left out: it says so again at every turn.
        var skippedMCP: Set<String> = []
    }

    /// The stop reason of a turn that was ended on request.
    private static let cancelled = "cancelled"

    let provider: ModelProvider
    let updates : AsyncStream<ACPSessionUpdate>

    private let profile     : ACPAgentProfile
    private let updatesYield: AsyncStream<ACPSessionUpdate>.Continuation
    private let decoder     = JSONDecoder()
    private let launch      : @Sendable (CLICommand) throws(ACPError) -> any CLIRunning

    private var state        : ACPConnectionState = .disconnected
    private var resolvedPath : String?
    private var sessions     : [String: SessionConfig] = [:]
    private var runs         = CLIRuns()
    private var toolKinds    : [String: (title: String, kind: ACPToolCallUpdate.Kind)] = [:]
    private var usage        : [String: TurnUsage] = [:]
    private var limits       : ProviderLimits?

    init(
        profile: ACPAgentProfile = ACPAgentProfile.defaultProfiles[.claudeCode]
            ?? ACPAgentProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "claude"),
        launch : @escaping @Sendable (CLICommand) throws(ACPError) -> any CLIRunning = { command throws(ACPError) in
            try CLIProcess(command)
        }
    ) {
        self.provider = profile.provider
        self.profile  = profile
        self.launch   = launch

        var captured: AsyncStream<ACPSessionUpdate>.Continuation?
        self.updates = AsyncStream<ACPSessionUpdate> { continuation in
            captured = continuation
        }
        guard let continuation = captured else {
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
        guard let path = StdioACPTransport.resolveExecutable(profile.executable) else {
            let error = ACPError.executableNotFound(profile.executable)
            setState(.failed(reason: error.localizedDescription))
            throw error
        }
        resolvedPath = path
        setState(
            .ready(
                agentName   : "Claude Code CLI",
                capabilities: ACPAgentCapabilities(
                    loadSession    : false,
                    resumeSession  : true,
                    forkSession    : false,
                    imageInput     : true,
                    embeddedText   : true,
                    pdfInput       : true,
                    supportsMCPHTTP: true,
                    supportsMCPSSE : true
                )
            )
        )
    }

    func disconnect() async {
        let running = runs.all
        runs = CLIRuns()
        sessions.removeAll()
        toolKinds.removeAll()
        usage.removeAll()
        setState(.disconnected)
        updatesYield.finish()
        for tool in running {
            await tool.stop()
        }
    }

    func newSession(
        cwd       : String,
        mcpServers: [MCPServerConfig]
    ) async throws(ACPError) -> String {
        guard state.isReady else { throw .processNotRunning }

        let sessionID = UUID().uuidString
        sessions[sessionID] = SessionConfig(
            cwd       : cwd,
            mcpServers: mcpServers.filter(\.isEnabled),
            remoteID  : nil,
            selection : nil
        )
        return sessionID
    }

    func sessionOptions(sessionID: String) async -> ACPSessionOptions {
        .providerDefault
    }

    func remoteSessionID(for sessionID: String) async -> String? {
        sessions[sessionID]?.remoteID
    }

    func lastTurnUsage(for sessionID: String) async -> TurnUsage? {
        usage[sessionID]
    }

    func configureSession(
        sessionID: String,
        selection: ModelSelection
    ) async throws(ACPError) {
        guard state.isReady, var config = sessions[sessionID] else {
            throw .processNotRunning
        }
        var normalized = selection
        normalized.model = selection.model.trimmingCharacters(in: .whitespacesAndNewlines)
        config.selection = normalized
        sessions[sessionID] = config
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
        guard let executablePath = resolvedPath,
              let config = sessions[sessionID] else {
            throw .processNotRunning
        }

        guard !blocks.isEmpty else {
            throw .notReady("Write a message or attach a file first.")
        }
        // Words alone go as an argument; files need the structured input.
        let words = blocks.compactMap { block in
            if case .text(let text) = block { text } else { nil }
        }
        let hasFiles = words.count < blocks.count

        var args = profile.arguments + [
            "--print",
            "--output-format=stream-json",
            "--verbose",
        ]
        if let modelID = config.selection?.model.trimmingCharacters(in: .whitespacesAndNewlines),
           !modelID.isEmpty {
            args += ["--model", modelID]
        }
        if let effort = config.selection?.acceptedEffort {
            args += ["--effort", effort.rawValue]
        }
        if let remoteID = config.remoteID {
            args += ["--resume", remoteID]
        }

        let mcpConfigFile = try writeMCPConfigIfNeeded(config.mcpServers)
        defer {
            if let mcpConfigFile {
                try? FileManager.default.removeItem(at: mcpConfigFile)
            }
        }
        if let mcpConfigFile {
            args += ["--mcp-config", mcpConfigFile.path]
        }
        let readable = hasFiles ? Self.readRules(for: blocks) : []
        if !readable.isEmpty {
            args += ["--allowedTools"] + readable
        }
        if hasFiles {
            args.append("--input-format=stream-json")
        } else {
            // `--mcp-config` takes any number of values and would take the prompt for one more.
            args += ["--", words.joined(separator: "\n")]
        }
        let input = hasFiles ? try Self.message(with: blocks) : nil

        // A stopped turn of this session may still be ending.
        await runs.current(for: sessionID)?.stop()
        guard !Task.isCancelled else { return Self.cancelled }

        usage[sessionID] = nil
        let tool = try launch(
            CLICommand(
                executable : executablePath,
                arguments  : args,
                directory  : config.cwd,
                environment: StdioACPTransport.mergedEnvironment(with: profile.environment),
                input      : input
            )
        )
        let runID     = runs.begin(tool, for: sessionID)
        var failure   : String?
        var stopReason = "end_turn"

        for await line in tool.lines {
            failure = parseLine(line, sessionID: sessionID, stop: &stopReason) ?? failure
        }
        let (status, diagnostics) = await tool.result()
        guard !runs.end(runID, for: sessionID) else { return Self.cancelled }
        if let limits {
            usage[sessionID, default: TurnUsage()].limits = limits
        }

        if let failure {
            throw .rpcError(code: ACPError.toolFailure, message: failure)
        }
        if status != 0 {
            throw .transportFailed(diagnostics.isEmpty ? "claude exited with status \(status)" : diagnostics)
        }

        return stopReason
    }

    /// Returns once the tool is gone, so nobody says it stopped while it still works.
    func cancel(sessionID: String) async throws(ACPError) {
        await runs.markStopped(sessionID)?.stop()
    }

    func respondToPermission(
        requestID: ACPRequestID,
        optionID : String?
    ) async throws(ACPError) {}

    // MARK: - Prompt

    /// One line of `--input-format=stream-json`: a user message in the shape of Anthropic's API.
    private static func message(with blocks: [ACPContentBlock]) throws(ACPError) -> Data {
        let content = blocks.compactMap { block -> JSONValue? in
            switch block {
            case .image(let data, let mimeType):
                return .object([
                    "type"  : .string("image"),
                    "source": source(data, mimeType),
                ])
            case .resource(_, let name, let mimeType, .blob(let data)):
                return .object([
                    "type"  : .string("document"),
                    "title" : .string(name),
                    "source": source(data, mimeType),
                ])
            case .text, .resource, .resourceLink:
                return block.plainText.map { .object(["type": .string("text"), "text": .string($0)]) }
            }
        }
        let message: JSONValue = .object([
            "type"   : .string("user"),
            "message": .object([
                "role"   : .string("user"),
                "content": .array(content),
            ]),
        ])
        do {
            return try JSONEncoder().encode(message) + Data([0x0A])
        } catch {
            throw .encodingFailed(error.localizedDescription)
        }
    }

    private static func source(_ data: String, _ mimeType: String) -> JSONValue {
        .object([
            "type"      : .string("base64"),
            "media_type": .string(mimeType),
            "data"      : .string(data),
        ])
    }

    /// Lets Claude read the very files the person attached, and nothing beside them: outside the project it
    /// would have to ask, and nobody can answer it here.
    private static func readRules(for blocks: [ACPContentBlock]) -> [String] {
        blocks.compactMap { block in
            guard case .resourceLink(let uri, _, _) = block else { return nil }

            // The rule is a pattern, as in `.gitignore`.
            let path = ACPContentBlock.path(uri).replacing(#/[\\*?\[\]()!]/#) { "\\" + $0.output }
            return "Read(/\(path)\(path.hasSuffix("/") ? "**" : ""))"
        }
    }

    // MARK: - Stream Parsing

    private func parseLine(
        _ data   : Data,
        sessionID: String,
        stop     : inout String
    ) -> String? {
        guard let json = try? decoder.decode(JSONValue.self, from: data),
              let type = json["type"]?.stringValue else {
            return nil
        }

        if let sid = json["session_id"]?.stringValue, !sid.isEmpty {
            sessions[sessionID]?.remoteID = sid
        }

        switch type {
        case "assistant":
            if let tokens = TurnUsage(claudeMessage: json)?.contextTokens {
                updatesYield.yield(.contextUpdated(sessionID: sessionID, tokens: tokens, window: nil))
            }
            let content = json["message"]?["content"]?.arrayValue ?? []
            for item in content {
                guard let kind = item["type"]?.stringValue else { continue }
                switch kind {
                case "thinking":
                    if let thought = item["thinking"]?.stringValue, !thought.isEmpty {
                        updatesYield.yield(.agentThoughtChunk(sessionID: sessionID, text: thought))
                    }
                case "text":
                    if let text = item["text"]?.stringValue, !text.isEmpty {
                        updatesYield.yield(.agentMessageChunk(sessionID: sessionID, text: text))
                        updatesYield.yield(.agentMessageEnded(sessionID: sessionID))
                    }
                case "tool_use":
                    let callID = item["id"]?.stringValue ?? UUID().uuidString
                    let name   = item["name"]?.stringValue ?? "Tool"
                    let toolKind = Self.toolKind(for: name)
                    let title  = Self.toolTitle(name: name, input: item["input"])
                    toolKinds[callID] = (title, toolKind)
                    updatesYield.yield(
                        .toolCall(
                            sessionID: sessionID,
                            update   : ACPToolCallUpdate(
                                toolCallID: callID,
                                title     : title,
                                kind      : toolKind,
                                status    : .inProgress
                            )
                        )
                    )
                default:
                    break
                }
            }

        case "user":
            let content = json["message"]?["content"]?.arrayValue ?? []
            for item in content where item["type"]?.stringValue == "tool_result" {
                guard let callID = item["tool_use_id"]?.stringValue else { continue }
                let isError = item["is_error"]?.boolValue ?? false
                let info    = toolKinds[callID] ?? (title: "Tool", kind: .other)
                updatesYield.yield(
                    .toolCallUpdate(
                        sessionID: sessionID,
                        update   : ACPToolCallUpdate(
                            toolCallID: callID,
                            title     : info.title,
                            kind      : info.kind,
                            status    : isError ? .failed : .completed,
                            output    : ACPToolCallUpdate.text(of: item["content"])
                        )
                    )
                )
            }

        case "system" where json["subtype"]?.stringValue == "init":
            reportSkippedMCPServers(json["mcp_server_errors"]?.arrayValue ?? [], sessionID: sessionID)

        case "system" where json["subtype"]?.stringValue == "compact_boundary":
            updatesYield.yield(.contextCompacted(sessionID: sessionID))

        case "rate_limit_event":
            limits = ProviderLimits(claudeEvent: json) ?? limits

        case "result":
            usage[sessionID] = TurnUsage(claudeResult: json)
            if let reason = json["stop_reason"]?.stringValue {
                stop = reason
            }
            if json["is_error"]?.boolValue == true {
                return json["result"]?.stringValue ?? "Claude CLI returned an error."
            }

        default:
            break
        }
        return nil
    }

    /// Shows each server Claude left out of the session as a step that failed, with its reason.
    private func reportSkippedMCPServers(
        _ errors : [JSONValue],
        sessionID: String
    ) {
        for error in errors {
            let name = error["name"]?.stringValue ?? "unknown"
            guard sessions[sessionID]?.skippedMCP.insert(name).inserted == true else { continue }

            updatesYield.yield(
                .toolCallUpdate(
                    sessionID: sessionID,
                    update   : ACPToolCallUpdate(
                        toolCallID: "mcp-server-\(name)",
                        title     : "MCP server “\(name)” is not available",
                        kind      : .other,
                        status    : .failed,
                        output    : error["message"]?.stringValue ?? error["type"]?.stringValue
                    )
                )
            )
        }
    }

    private func setState(_ next: ACPConnectionState) {
        guard state != next else { return }
        state = next
        updatesYield.yield(.connectionStateChanged(provider: provider, state: next))
    }

    private func writeMCPConfigIfNeeded(_ servers: [MCPServerConfig]) throws(ACPError) -> URL? {
        guard !servers.isEmpty else { return nil }

        var dict: [String: JSONValue] = [:]
        for server in servers {
            switch server.transport {
            case .stdio(let command, let args, let env):
                dict[server.name] = .object([
                    "command": .string(command),
                    "args"   : .array(args.map(JSONValue.string)),
                    "env"    : .object(env.mapValues(JSONValue.string)),
                ])
            case .http(let url, let headers):
                dict[server.name] = Self.remoteServer(type: "http", url: url, headers: headers)
            case .sse(let url, let headers):
                dict[server.name] = Self.remoteServer(type: "sse", url: url, headers: headers)
            }
        }
        let payload: JSONValue = .object(["mcpServers": .object(dict)])
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-mcp-\(UUID().uuidString).json")
        do {
            let data = try JSONEncoder().encode(payload)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw .encodingFailed(error.localizedDescription)
        }
    }

    /// Claude skips an entry with a `url` and no `type`.
    private static func remoteServer(
        type   : String,
        url    : URL,
        headers: [String: String]
    ) -> JSONValue {
        .object([
            "type"   : .string(type),
            "url"    : .string(url.absoluteString),
            "headers": .object(headers.mapValues(JSONValue.string)),
        ])
    }

    private static func toolKind(for name: String) -> ACPToolCallUpdate.Kind {
        switch name.lowercased() {
        case "read", "glob", "grep", "ls": .read
        case "edit", "write", "notebookedit": .edit
        case "bash": .execute
        default: .other
        }
    }

    private static func toolTitle(name: String, input: JSONValue?) -> String {
        if let path = input?["file_path"]?.stringValue { return path }
        if let command = input?["command"]?.stringValue { return command }
        if let pattern = input?["pattern"]?.stringValue { return pattern }
        return name
    }
}
#endif
