#if os(macOS)
import Foundation

/// Translates streamed `ACPSessionUpdate` events into CoCo's `ConversationWriting` store so tool
/// steps, reasoning chunks, streamed replies, and final completion render natively in the transcript.
///
/// What the agent says before and after its tools are messages of their own, in the order they came.
@MainActor
final class ACPTurnAdapter {

    private let store          : any ConversationWriting
    let conversationID         : UUID
    private let assistantID    : UUID
    private let onToolStarted  : () -> Void
    private let onRefresh      : () -> Void

    private var assistantMessageID: UUID?
    private var accumulatedText   = ""
    private var accumulatedThought = ""
    private var thoughtLogged     = false
    private var hasFinished       = false
    private var isInterrupted     = false
    private var seenToolCallIDs   = Set<String>()
    /// What each call said of itself, which an agent need not say again as it ends.
    private var calls             = [String: ACPToolCallUpdate]()
    private var startedTools      = Set<String>()
    /// The turn was cut loose: what its agent still says is not written.
    private(set) var isDetached   = false
    private var isDrained         = false
    private var drainWaiters      = [UUID: CheckedContinuation<Bool, Never>]()

    init(
        store         : any ConversationWriting,
        conversationID: UUID,
        assistantID   : UUID = UUID(),
        onToolStarted : @escaping () -> Void = {},
        onRefresh     : @escaping () -> Void
    ) {
        self.store          = store
        self.conversationID = conversationID
        self.assistantID    = assistantID
        self.onToolStarted  = onToolStarted
        self.onRefresh      = onRefresh
    }

    func beginTurn() async {
        _ = await store.appendEvent(
            in      : conversationID,
            authorID: assistantID,
            type    : .executionStarted
        )
        onRefresh()
    }

    func consume(_ update: ACPSessionUpdate) async {
        if case .turnCompleted = update {
            markDrained()
            return
        }
        guard !isDetached, !isInterrupted else { return }

        switch update {
        case .agentThoughtChunk(_, let text):
            await endMessage()
            accumulatedThought += text
            let line = accumulatedThought.trimmingCharacters(in: .whitespacesAndNewlines)
            if !thoughtLogged, !line.isEmpty {
                thoughtLogged = true
                _ = await store.appendEvent(
                    in      : conversationID,
                    authorID: assistantID,
                    type    : .toolStarted,
                    summary : "Thought: \(Self.compactLine(line))…"
                )
                onRefresh()
            }

        case .toolCall(_, let reported), .toolCallUpdate(_, let reported):
            let call = reported.merged(into: calls[reported.toolCallID])
            calls[call.toolCallID] = call
            // Only a new call: one that ends late may do so in the middle of a sentence.
            if startedTools.insert(call.toolCallID).inserted {
                await endMessage()
                onToolStarted()
            }
            let eventType: ConversationEventType = switch call.status {
            case .failed:    .toolFailed
            case .completed: .toolCompleted
            default:         .toolStarted
            }
            let summary = Self.formatToolSummary(call)
            guard !summary.isEmpty else { return }

            // Avoid flooding the transcript with duplicate identical `in_progress` updates.
            let key = "\(call.toolCallID):\(call.status?.rawValue ?? "none"):\(summary)"
            guard seenToolCallIDs.insert(key).inserted else { return }

            _ = await store.appendEvent(
                in      : conversationID,
                authorID: assistantID,
                type    : eventType,
                summary : summary,
                detail  : Self.detail(of: call)
            )
            onRefresh()

        case .agentMessageChunk(_, let text):
            accumulatedText += text
            if let messageID = assistantMessageID {
                await store.updateMessage(
                    messageID,
                    in      : conversationID,
                    text    : accumulatedText,
                    delivery: .responding
                )
                await keepInterrupted(messageID)
            } else if accumulatedText.contains(where: { !$0.isWhitespace }) {
                let created = await store.appendMessage(
                    in      : conversationID,
                    authorID: assistantID,
                    text    : accumulatedText,
                    delivery: .responding
                )
                assistantMessageID = created.id
                await keepInterrupted(created.id)
            }
            onRefresh()

        case .agentMessageEnded:
            await endMessage()

        case .turnCompleted, .plan, .permissionRequested, .contextUpdated, .contextCompacted, .connectionStateChanged:
            break
        }
    }

    func detach() {
        isDetached = true
    }

    /// Everything the agent said in the turn was handed over, or there is nobody left to do it.
    func markDrained() {
        isDrained = true
        let waiters = drainWaiters.values
        drainWaiters.removeAll()
        for waiter in waiters {
            waiter.resume(returning: true)
        }
    }

    /// Returns once the turn has nothing more to say, or false when `limit` is over first.
    func waitUntilDrained(within limit: Duration) async -> Bool {
        guard !isDrained else { return true }

        let id = UUID()
        let timer = Task {
            try await Task.sleep(for: limit)
            drainWaiters.removeValue(forKey: id)?.resume(returning: false)
        }
        defer { timer.cancel() }
        return await withCheckedContinuation { drainWaiters[id] = $0 }
    }

    /// Closes the turn. Call it once every update was consumed.
    func finishIfNeeded(stopReason: String = "end_turn") async {
        guard !hasFinished else { return }
        hasFinished = true

        await endMessage()
        let shortfall = Self.shortfall(of: stopReason)
        _ = await store.appendEvent(
            in      : conversationID,
            authorID: assistantID,
            type    : shortfall == nil ? .executionCompleted : .executionFailed,
            summary : shortfall == nil ? "" : "Failed",
            detail  : shortfall
        )
        onRefresh()
    }

    /// The turn was stopped or failed: what it said so far stays, marked as cut short, and nothing more is taken in.
    func interrupt() async {
        guard !hasFinished else { return }
        hasFinished   = true
        isInterrupted = true

        await endMessage(as: .interrupted)
        onRefresh()
    }

    /// Words that were being written while the turn was interrupted belong to it too.
    private func keepInterrupted(_ messageID: UUID) async {
        guard isInterrupted else { return }

        await store.updateMessage(
            messageID,
            in      : conversationID,
            text    : nil,
            delivery: .interrupted
        )
    }

    /// Why an answer that ended for `stopReason` is not a whole one, or nil when it is.
    static func shortfall(of stopReason: String) -> String? {
        switch stopReason {
        case "refusal":
            "The agent declined to go on with this request."
        case "max_tokens":
            "The answer was cut short: it reached the model’s token limit."
        case "model_context_window_exceeded":
            "The answer was cut short: the model’s context window is full."
        case "max_turn_requests":
            "The agent stopped early: it reached the most steps it may take in one turn."
        case "error":
            "The agent ended the turn with an error."
        default:
            nil
        }
    }

    /// The message under way is whole, or as whole as it will be: more words make another.
    private func endMessage(as delivery: MessageDelivery = .completed) async {
        guard let messageID = assistantMessageID else {
            accumulatedText = ""
            return
        }

        let text = accumulatedText
        assistantMessageID = nil
        accumulatedText    = ""
        await store.updateMessage(
            messageID,
            in      : conversationID,
            text    : text,
            delivery: delivery
        )
    }

    /// The most characters of a tool's output kept at each end, as every one of them is saved with the chat.
    private static let keptOutput = (start: 6_000, end: 6_000)

    /// What a command printed, or what any tool failed with; not what a tool read, which is in the file.
    private static func detail(of call: ACPToolCallUpdate) -> String? {
        guard call.status == .failed || call.status == .completed && call.kind == .execute else { return nil }

        var text = call.output ?? ""
        // `utf8.count` is known without walking an output that can be very long.
        if text.utf8.count > keptOutput.start + keptOutput.end + 200 {
            text = "\(text.prefix(keptOutput.start))\n\(ToolStep.cutMark)\n\(text.suffix(keptOutput.end))"
        }
        text = text
            .replacing(/\u{1B}\[[0-9;?]*[ -\/]*[@-~]/, with: "")
            .replacing(/<\/?tool_use_error>/, with: "")
            .trimmingCharacters(in: .newlines)
        // As Claude writes it, so every agent's reads the same.
        if let code = call.exitCode, code != 0, !text.hasPrefix("Exit code ") { text = "Exit code \(code)\n\(text)" }
        return text.isEmpty ? nil : text
    }

    private static func formatToolSummary(_ call: ACPToolCallUpdate) -> String {
        let baseTitle = (call.title ?? call.locations.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseTitle.isEmpty else { return "" }

        if call.status == .failed {
            return "Error: \(baseTitle)"
        }
        let suffix = call.status == .inProgress || call.status == .pending ? "…" : ""
        switch call.kind {
        case .read, .search:
            return baseTitle.lowercased().hasPrefix("read ") ? "\(baseTitle)\(suffix)" : "Read \(baseTitle)\(suffix)"
        case .edit, .delete, .move:
            return baseTitle.lowercased().hasPrefix("edited ") ? "\(baseTitle)\(suffix)" : "Edited \(baseTitle)\(suffix)"
        case .execute:
            return baseTitle.lowercased().hasPrefix("ran ") ? "\(baseTitle)\(suffix)" : "Ran \(baseTitle)\(suffix)"
        case .think:
            return "Thought: \(compactLine(baseTitle))\(suffix)"
        default:
            return "\(baseTitle)\(suffix)"
        }
    }

    private static func compactLine(_ text: String) -> String {
        let flattened = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return flattened.count > 120 ? String(flattened.prefix(119)) + "…" : flattened
    }
}
#endif
