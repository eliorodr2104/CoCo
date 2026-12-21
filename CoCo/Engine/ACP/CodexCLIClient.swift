#if os(macOS)
import Foundation

/// Adapts the local `codex` CLI (`codex exec --json`) to `ACPClientProtocol` so CoCo can run
/// real Codex turns and resume threads without requiring a separate ACP wrapper binary.
actor CodexCLIClient: ACPClientProtocol {

    private struct SessionConfig: Sendable {
        let cwd      : String
        var threadID : String?
        var selection: ModelSelection?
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

    init(
        profile: ACPAgentProfile = ACPAgentProfile.defaultProfiles[.codex]
            ?? ACPAgentProfile(provider: .codex, bridge: .codexCLI, executable: "codex")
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
                agentName   : "Codex CLI",
                capabilities: ACPAgentCapabilities(
                    loadSession    : false,
                    resumeSession  : true,
                    forkSession    : false,
                    imageInput     : false,
                    supportsMCPHTTP: false,
                    supportsMCPSSE : false
                )
            )
        )
    }

    func disconnect() async {
        activeProcess?.terminate()
        activeProcess = nil
        sessions.removeAll()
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
            cwd      : cwd,
            threadID : nil,
            selection: nil
        )
        return sessionID
    }

    func sessionOptions(sessionID: String) async -> ACPSessionOptions {
        .providerDefault
    }

    func remoteSessionID(for sessionID: String) async -> String? {
        sessions[sessionID]?.threadID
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

        var args = profile.arguments
        let modelArgs: [String]
        if let modelID = config.selection?.model.trimmingCharacters(in: .whitespacesAndNewlines),
           !modelID.isEmpty {
            modelArgs = ["-m", modelID]
        } else {
            modelArgs = []
        }
        if let threadID = config.threadID {
            args += ["exec", "resume", "--json", "--skip-git-repo-check"] + modelArgs + [threadID, promptText]
        } else {
            args += ["exec", "--json", "--skip-git-repo-check", "-C", config.cwd] + modelArgs + [promptText]
        }

        let proc   = Process()
        let stdout = Pipe()
        let stderr = Pipe()

        proc.executableURL       = URL(fileURLWithPath: executablePath)
        proc.arguments           = args
        proc.currentDirectoryURL = URL(fileURLWithPath: config.cwd)
        proc.environment         = StdioACPTransport.mergedEnvironment(with: profile.environment)
        proc.standardOutput      = stdout
        proc.standardError       = stderr

        var buffer    = Data()
        var threadID  = config.threadID
        var failedMsg : String?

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
                if let err = parseLine(
                    line,
                    sessionID: sessionID,
                    threadID : &threadID
                ) {
                    failedMsg = err
                }
            }
        }
        if !buffer.isEmpty,
           let err = parseLine(
               buffer,
               sessionID: sessionID,
               threadID : &threadID
           ) {
            failedMsg = err
        }

        let stderrData = errHandle.readDataToEndOfFile()
        proc.waitUntilExit()

        config.threadID     = threadID
        sessions[sessionID] = config

        if let failedMsg {
            throw .rpcError(code: -1, message: failedMsg)
        }
        if proc.terminationStatus != 0 {
            let diag = String(data: stderrData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw .transportFailed(diag.isEmpty ? "codex exited with status \(proc.terminationStatus)" : diag)
        }

        updatesYield.yield(
            .turnCompleted(
                sessionID : sessionID,
                stopReason: "end_turn"
            )
        )
        return "end_turn"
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
        threadID : inout String?
    ) -> String? {
        guard let json = try? decoder.decode(JSONValue.self, from: data),
              let type = json["type"]?.stringValue else {
            return nil
        }

        switch type {
        case "thread.started":
            if let id = json["thread_id"]?.stringValue, !id.isEmpty {
                threadID = id
            }

        case "item.started", "item.updated", "item.completed":
            guard let item = json["item"],
                  let itemType = item["type"]?.stringValue else {
                return nil
            }
            let itemID   = item["id"]?.stringValue ?? UUID().uuidString
            let isDone   = type == "item.completed"
            let status: ACPToolCallUpdate.Status = isDone ? .completed : .inProgress

            switch itemType {
            case "reasoning":
                if let text = item["text"]?.stringValue, !text.isEmpty {
                    updatesYield.yield(.agentThoughtChunk(sessionID: sessionID, text: text))
                }
            case "agent_message":
                if isDone, let text = item["text"]?.stringValue, !text.isEmpty {
                    updatesYield.yield(.agentMessageChunk(sessionID: sessionID, text: text))
                }
            case "command_execution":
                let command = item["command"]?.stringValue ?? "command"
                let failed  = isDone && (item["exit_code"]?.intValue ?? 0) != 0
                updatesYield.yield(
                    .toolCallUpdate(
                        sessionID: sessionID,
                        update   : ACPToolCallUpdate(
                            toolCallID: itemID,
                            title     : command,
                            kind      : .execute,
                            status    : failed ? .failed : status
                        )
                    )
                )
            case "file_change":
                let paths = item["changes"]?.arrayValue?.compactMap { $0["path"]?.stringValue } ?? []
                let title = paths.isEmpty ? "Updated files" : paths.joined(separator: ", ")
                updatesYield.yield(
                    .toolCallUpdate(
                        sessionID: sessionID,
                        update   : ACPToolCallUpdate(
                            toolCallID: itemID,
                            title     : title,
                            kind      : .edit,
                            status    : status
                        )
                    )
                )
            case "mcp_tool_call":
                let title = item["tool"]?.stringValue ?? item["server"]?.stringValue ?? "MCP tool"
                let failed = item["status"]?.stringValue == "failed"
                updatesYield.yield(
                    .toolCallUpdate(
                        sessionID: sessionID,
                        update   : ACPToolCallUpdate(
                            toolCallID: itemID,
                            title     : title,
                            kind      : .other,
                            status    : failed ? .failed : status
                        )
                    )
                )
            default:
                break
            }

        case "turn.failed":
            return json["error"]?["message"]?.stringValue ?? "Codex turn failed."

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
}
#endif
