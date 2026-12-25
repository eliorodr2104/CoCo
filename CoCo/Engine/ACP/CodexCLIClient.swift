#if os(macOS)
import Foundation

/// Adapts the local `codex` CLI (`codex exec --json`) to `ACPClientProtocol` so CoCo can run
/// real Codex turns and resume threads without requiring a separate ACP wrapper binary.
actor CodexCLIClient: ACPClientProtocol {

    private struct SessionConfig: Sendable {
        let cwd      : String
        var threadID : String?
        var selection: ModelSelection?
        /// The thread's running totals after its last completed turn.
        var total    : TurnUsage?
    }

    /// The stop reason of a turn that was ended on request.
    private static let cancelled = "cancelled"

    let provider: ModelProvider
    let updates : AsyncStream<ACPSessionUpdate>

    private let profile     : ACPAgentProfile
    private let updatesYield: AsyncStream<ACPSessionUpdate>.Continuation
    private let decoder     = JSONDecoder()
    private let launch      : @Sendable (CLICommand) throws(ACPError) -> any CLIRunning
    /// Says how full a thread's context is, which `codex exec` does not.
    private let contextReader: CodexContextReader?

    private var state        : ACPConnectionState = .disconnected
    private var resolvedPath : String?
    private var sessions     : [String: SessionConfig] = [:]
    private var runs         = CLIRuns()
    private var usage        : [String: TurnUsage] = [:]

    init(
        profile: ACPAgentProfile = ACPAgentProfile.defaultProfiles[.codex]
            ?? ACPAgentProfile(provider: .codex, bridge: .codexCLI, executable: "codex"),
        contextReader: CodexContextReader? = nil,
        launch : @escaping @Sendable (CLICommand) throws(ACPError) -> any CLIRunning = { command throws(ACPError) in
            try CLIProcess(command)
        }
    ) {
        self.provider = profile.provider
        self.profile  = profile
        self.launch   = launch
        self.contextReader = contextReader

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
                    imageInput     : true,
                    embeddedText   : true,
                    supportsMCPHTTP: false,
                    supportsMCPSSE : false
                )
            )
        )
    }

    func disconnect() async {
        let running = runs.all
        runs = CLIRuns()
        sessions.removeAll()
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
        let words    = blocks.compactMap(\.plainText).joined(separator: "\n\n")
        let pictures = try Self.writePictures(in: blocks)
        defer {
            for picture in pictures {
                try? FileManager.default.removeItem(at: picture)
            }
        }
        // On standard input, which is what `-` stands for: anyone on this Mac can read the arguments of a process, and
        // with files the prompt can be longer than one may be.
        let prompt     = "-"
        let input      = Data((words.isEmpty ? "See the attached files." : words).utf8)
        // `--image` takes any number of values: another option has to follow it, not the prompt.
        let imageFlags = pictures.flatMap { ["--image", $0.path] }

        var args = profile.arguments
        var options: [String] = []
        if let modelID = config.selection?.model.trimmingCharacters(in: .whitespacesAndNewlines),
           !modelID.isEmpty {
            options += ["-m", modelID]
        }
        if let effort = config.selection?.acceptedEffort() {
            options += ["-c", "model_reasoning_effort=\"\(effort.rawValue)\""]
        }
        // After `--` nothing is taken for an option.
        if let threadID = config.threadID {
            args += ["exec", "resume"] + imageFlags + ["--json", "--skip-git-repo-check"] + options + ["--", threadID, prompt]
        } else {
            args += ["exec"] + imageFlags + ["--json", "--skip-git-repo-check", "-C", config.cwd] + options + ["--", prompt]
        }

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
        for await line in tool.lines {
            failure = parseLine(line, sessionID: sessionID) ?? failure
        }
        let (status, diagnostics) = await tool.result()
        guard !runs.end(runID, for: sessionID) else { return Self.cancelled }

        if let contextReader, let threadID = sessions[sessionID]?.threadID,
           let context = await contextReader.context(of: threadID) {
            usage[sessionID, default: TurnUsage()].contextTokens = context.contextTokens
            usage[sessionID]?.contextWindow = context.contextWindow
            usage[sessionID]?.wasCompacted  = context.wasCompacted
        }

        if let failure {
            throw .rpcError(code: ACPError.toolFailure, message: failure)
        }
        if status != 0 {
            throw .transportFailed(diagnostics.isEmpty ? "codex exited with status \(status)" : diagnostics)
        }

        return "end_turn"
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

    /// Codex takes pictures as files. These are named here, as it would cut a name in two at a comma.
    private static func writePictures(in blocks: [ACPContentBlock]) throws(ACPError) -> [URL] {
        var files: [URL] = []
        for case .image(let base64, let mimeType) in blocks {
            guard let data = Data(base64Encoded: base64) else { continue }

            let ext = AttachmentKind.allCases.first { $0.mediaType == mimeType }?.fileExtension ?? "png"
            do {
                files.append(try CLITemporaryFile.write(data, for: .image, extension: ext))
            } catch {
                for file in files {
                    try? FileManager.default.removeItem(at: file)
                }
                throw .notReady("Could not prepare a picture for Codex: \(error.localizedDescription)")
            }
        }
        return files
    }

    // MARK: - Stream Parsing

    private func parseLine(
        _ data   : Data,
        sessionID: String
    ) -> String? {
        guard let json = try? decoder.decode(JSONValue.self, from: data),
              let type = json["type"]?.stringValue else {
            return nil
        }

        switch type {
        case "thread.started":
            if let id = json["thread_id"]?.stringValue, !id.isEmpty {
                sessions[sessionID]?.threadID = id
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
                // Whole each time it is told of; the next one is a paragraph of its own.
                if isDone, let text = item["text"]?.stringValue, !text.isEmpty {
                    updatesYield.yield(.agentThoughtChunk(sessionID: sessionID, text: text + "\n\n"))
                }
            case "agent_message":
                if isDone, let text = item["text"]?.stringValue, !text.isEmpty {
                    updatesYield.yield(.agentMessageChunk(sessionID: sessionID, text: text))
                    updatesYield.yield(.agentMessageEnded(sessionID: sessionID))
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
                            status    : failed ? .failed : status,
                            output    : isDone ? item["aggregated_output"]?.stringValue : nil,
                            exitCode  : isDone ? item["exit_code"]?.intValue : nil
                        )
                    )
                )
            case "file_change":
                let paths = item["changes"]?.arrayValue?.compactMap { $0["path"]?.stringValue } ?? []
                let title = paths.isEmpty ? "Updated files" : paths.joined(separator: ", ")
                let isDeletion = !paths.isEmpty && item["changes"]?.arrayValue?.allSatisfy { $0["kind"]?.stringValue == "delete" } == true
                updatesYield.yield(
                    .toolCallUpdate(
                        sessionID: sessionID,
                        update   : ACPToolCallUpdate(
                            toolCallID: itemID,
                            title     : title,
                            kind      : isDeletion ? .delete : .edit,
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
                            status    : failed ? .failed : status,
                            output    : failed ? item["error"]?["message"]?.stringValue : nil
                        )
                    )
                )
            default:
                break
            }

        case "turn.completed":
            let total = TurnUsage(codexTotal: json["usage"])
            usage[sessionID] = total.since(sessions[sessionID]?.total)
            sessions[sessionID]?.total = total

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
