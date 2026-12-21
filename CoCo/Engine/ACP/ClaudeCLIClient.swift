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
    }

    let provider: ModelProvider
    let updates : AsyncStream<ACPSessionUpdate>

    private let profile     : ACPAgentProfile
    private let updatesYield: AsyncStream<ACPSessionUpdate>.Continuation
    private let decoder     = JSONDecoder()

    private var state        : ACPConnectionState = .disconnected
    private var resolvedPath : String?
    private var sessions     : [String: SessionConfig] = [:]
    private var activeProcess: Process?
    private var toolKinds    : [String: (title: String, kind: ACPToolCallUpdate.Kind)] = [:]

    init(
        profile: ACPAgentProfile = ACPAgentProfile.defaultProfiles[.claudeCode]
            ?? ACPAgentProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "claude")
    ) {
        self.provider = profile.provider
        self.profile  = profile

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
                    imageInput     : false,
                    supportsMCPHTTP: true,
                    supportsMCPSSE : true
                )
            )
        )
    }

    func disconnect() async {
        activeProcess?.terminate()
        activeProcess = nil
        sessions.removeAll()
        toolKinds.removeAll()
        setState(.disconnected)
        updatesYield.finish()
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
        guard let executablePath = resolvedPath,
              var config = sessions[sessionID] else {
            throw .processNotRunning
        }

        let promptText = blocks.compactMap { block -> String? in
            switch block {
            case .text(let text):                 text
            case .resourceLink(_, let name, _):   "[\(name)]"
            case .image:                          nil
            }
        }
        .joined(separator: "\n")

        guard !promptText.isEmpty else {
            throw .invalidResponse("Prompt contains no text content.")
        }

        var args = profile.arguments + [
            "--print",
            "--output-format=stream-json",
            "--verbose",
        ]
        if let modelID = config.selection?.model.trimmingCharacters(in: .whitespacesAndNewlines),
           !modelID.isEmpty {
            args += ["--model", modelID]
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
        args.append(promptText)

        let proc   = Process()
        let stdout = Pipe()
        let stderr = Pipe()

        proc.executableURL       = URL(fileURLWithPath: executablePath)
        proc.arguments           = args
        proc.currentDirectoryURL = URL(fileURLWithPath: config.cwd)
        proc.environment         = StdioACPTransport.mergedEnvironment(with: profile.environment)
        proc.standardOutput      = stdout
        proc.standardError       = stderr

        var buffer     = Data()
        var stderrData = Data()
        var stopReason = "end_turn"
        var remoteID   = config.remoteID
        var failedMsg  : String?

        let outHandle = stdout.fileHandleForReading
        let errHandle = stderr.fileHandleForReading

        activeProcess = proc
        defer {
            outHandle.readabilityHandler = nil
            errHandle.readabilityHandler = nil
            activeProcess = nil
        }

        do {
            try proc.run()
        } catch {
            throw .transportFailed(error.localizedDescription)
        }

        while true {
            let chunk = outHandle.availableData
            if chunk.isEmpty { break }
            buffer.append(chunk)
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = buffer.subdata(in: buffer.startIndex..<newline)
                buffer.removeSubrange(buffer.startIndex...newline)
                if let event = parseLine(
                    line,
                    sessionID: sessionID,
                    remoteID : &remoteID,
                    stop     : &stopReason
                ) {
                    failedMsg = event
                }
            }
        }
        if !buffer.isEmpty,
           let event = parseLine(
               buffer,
               sessionID: sessionID,
               remoteID : &remoteID,
               stop     : &stopReason
           ) {
            failedMsg = event
        }
        stderrData = errHandle.readDataToEndOfFile()
        proc.waitUntilExit()

        config.remoteID     = remoteID
        sessions[sessionID] = config

        if let failedMsg {
            throw .rpcError(code: -1, message: failedMsg)
        }
        if proc.terminationStatus != 0 {
            let diag = String(data: stderrData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw .transportFailed(diag.isEmpty ? "claude exited with status \(proc.terminationStatus)" : diag)
        }

        updatesYield.yield(
            .turnCompleted(
                sessionID : sessionID,
                stopReason: stopReason
            )
        )
        return stopReason
    }

    func cancel(sessionID: String) async throws(ACPError) {
        activeProcess?.terminate()
        activeProcess = nil
    }

    func respondToPermission(
        requestID: Int,
        optionID : String?
    ) async throws(ACPError) {}

    // MARK: - Stream Parsing

    private func parseLine(
        _ data   : Data,
        sessionID: String,
        remoteID : inout String?,
        stop     : inout String
    ) -> String? {
        guard let json = try? decoder.decode(JSONValue.self, from: data),
              let type = json["type"]?.stringValue else {
            return nil
        }

        if let sid = json["session_id"]?.stringValue, !sid.isEmpty {
            remoteID = sid
        }

        switch type {
        case "assistant":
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
                            status    : isError ? .failed : .completed
                        )
                    )
                )
            }

        case "result":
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
            case .http(let url, let headers), .sse(let url, let headers):
                dict[server.name] = .object([
                    "url"    : .string(url.absoluteString),
                    "headers": .object(headers.mapValues(JSONValue.string)),
                ])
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
