#if os(macOS)
import Foundation

/// Translates streamed `ProviderSessionUpdate` events into CoCo's `ConversationWriting` store so tool
/// steps, reasoning chunks, streamed replies, and final completion render natively in the transcript.
///
/// What the agent says before and after its tools are messages of their own, in the order they came. The first words of
/// each are written at once, and the rest in groups, as an agent can send a hundred pieces a second.
@MainActor
final class ProviderTurnAdapter {

    private let store          : any ConversationWriting
    let conversationID         : UUID
    private let assistantID    : UUID
    private let onToolStarted  : () -> Void
    private let onRefresh      : () -> Void
    /// Hears all that a message says so far, each time it is written, and whether more of it is to come.
    private let onWords        : (_ text: String, _ message: UUID, _ goesOn: Bool) -> Void
    /// How long words may wait for more before they are written together.
    private let writeInterval  : Duration

    private var assistantMessageID: UUID?
    private var accumulatedText   = ""
    /// The reasoning under way, whose words are added to its one event.
    private var thoughtEventID    : UUID?
    private var accumulatedThought = ""
    /// The message or the reasoning under way, of which there is only one at a time, has words the store has not.
    private var hasUnwrittenWords = false
    private var writing           : Task<Void, Never>?
    private var hasFinished       = false
    private var isInterrupted     = false
    private var seenToolCallIDs   = Set<String>()
    /// What each call said of itself, which an agent need not say again as it ends.
    private var calls             = [String: ProviderToolCallUpdate]()
    private var startedTools      = Set<String>()
    /// The event each command under way has, and what it printed that the store does not know of yet.
    private var runningEvents     = [String: UUID]()
    private var unwrittenOutput   = [String: String]()
    /// Commands whose event has some of their output under it.
    private var shownOutput       = Set<String>()
    private var outputWriting     : Task<Void, Never>?
    /// The turn's one plan, and the notices by what they are about: a later one changes what is there.
    private var planEventID       : UUID?
    private var noticeEventIDs    = [String: UUID]()
    /// The turn was cut loose: what its agent still says is not written.
    private(set) var isDetached   = false
    private var isDrained         = false
    private var drainWaiters      = [UUID: CheckedContinuation<Bool, Never>]()

    init(
        store         : any ConversationWriting,
        conversationID: UUID,
        assistantID   : UUID = UUID(),
        writeInterval : Duration = .milliseconds(32),
        onToolStarted : @escaping () -> Void = {},
        onWords       : @escaping (_ text: String, _ message: UUID, _ goesOn: Bool) -> Void = { _, _, _ in },
        onRefresh     : @escaping () -> Void
    ) {
        self.store          = store
        self.conversationID = conversationID
        self.assistantID    = assistantID
        self.writeInterval  = writeInterval
        self.onToolStarted  = onToolStarted
        self.onWords        = onWords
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

    func consume(_ update: ProviderSessionUpdate) async {
        if case .turnCompleted = update {
            markDrained()
            return
        }
        guard !isDetached, !isInterrupted else { return }

        switch update {
        case .agentThoughtChunk(_, let text):
            await endMessage()
            accumulatedThought += text
            guard thoughtEventID == nil else {
                writeSoon()
                return
            }
            guard accumulatedThought.contains(where: { !$0.isWhitespace }) else { return }

            thoughtEventID = await store.appendEvent(
                in      : conversationID,
                authorID: assistantID,
                type    : .toolStarted,
                summary : Self.summary(ofThought: accumulatedThought)
            ).id
            onRefresh()

        case .toolCall(_, let reported), .toolCallUpdate(_, let reported):
            let call = reported.merged(into: calls[reported.toolCallID])
            calls[call.toolCallID] = call
            if call.kind == .execute, call.status != .completed, call.status != .failed, let output = reported.output, runningEvents[call.toolCallID] != nil {
                unwrittenOutput[call.toolCallID] = output
                writeOutputSoon()
            }
            // Only a new call: one that ends late may do so in the middle of a sentence.
            if startedTools.insert(call.toolCallID).inserted {
                await endMessage()
                await endThought()
                onToolStarted()
            } else {
                await writeNow()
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

            unwrittenOutput[call.toolCallID] = eventType == .toolStarted ? unwrittenOutput[call.toolCallID] : nil
            let event = await store.appendEvent(
                in      : conversationID,
                authorID: assistantID,
                type    : eventType,
                summary : summary,
                detail  : Self.detail(of: call)
            )
            if eventType == .toolStarted {
                // The first of them is the one its step begins with.
                runningEvents[call.toolCallID] = runningEvents[call.toolCallID] ?? event.id
            } else if let running = runningEvents.removeValue(forKey: call.toolCallID), shownOutput.remove(call.toolCallID) != nil {
                // All of it stands under the end now, and need not be saved twice.
                await store.updateEvent(running, in: conversationID, detail: nil)
            }
            onRefresh()

        case .agentMessageChunk(_, let text):
            await endThought()
            accumulatedText += text
            guard assistantMessageID == nil else {
                writeSoon()
                return
            }
            guard accumulatedText.contains(where: { !$0.isWhitespace }) else { return }

            let created = await store.appendMessage(
                in      : conversationID,
                authorID: assistantID,
                text    : accumulatedText,
                delivery: .responding
            )
            assistantMessageID = created.id
            onWords(accumulatedText, created.id, true)
            await keepInterrupted(created.id)
            onRefresh()

        case .agentMessageEnded:
            await endMessage()

        case .plan(_, let steps):
            await writeNow()
            planEventID = await say(PlanStep.written(steps), as: .planUpdated, over: planEventID)

        case .notice(_, let notice):
            await writeNow()
            noticeEventIDs[notice.key] = await say(notice.text, as: .notice, over: noticeEventIDs[notice.key])

        case .turnCompleted, .permissionRequested, .questionsSettled, .commandsOffered, .contextUpdated, .contextCompacted,
             .connectionStateChanged, .costUpdated, .limitsUpdated:
            await writeNow()
        }
    }

    /// Writes `summary` in the event `known`, or in a new one, and returns which.
    private func say(
        _ summary : String,
        as type   : ConversationEventType,
        over known: UUID?
    ) async -> UUID {
        defer { onRefresh() }
        if let known {
            await store.updateEvent(known, in: conversationID, summary: summary)
            return known
        }
        return await store.appendEvent(in: conversationID, authorID: assistantID, type: type, summary: summary).id
    }

    /// Puts what commands printed under their lines, with all that they print within `writeInterval`.
    private func writeOutputSoon() {
        guard outputWriting == nil else { return }

        outputWriting = Task {
            while !unwrittenOutput.isEmpty {
                try? await Task.sleep(for: writeInterval)
                let printed = unwrittenOutput
                unwrittenOutput = [:]
                for (call, output) in printed {
                    let tail = await Self.tail(of: output)
                    // It can have ended meanwhile, or the turn with it.
                    guard !isDetached, !hasFinished, let event = runningEvents[call] else { continue }

                    shownOutput.insert(call)
                    await store.updateEvent(event, in: conversationID, detail: tail)
                    onRefresh()
                }
            }
            outputWriting = nil
        }
    }

    @concurrent
    nonisolated private static func tail(of output: String) async -> String {
        LiveOutput.tail(of: output)
    }

    /// Writes the words that came, with all that follow them within `writeInterval`.
    private func writeSoon() {
        hasUnwrittenWords = true
        guard writing == nil else { return }

        writing = Task {
            // Words that come during a write wait for the next one.
            while hasUnwrittenWords {
                try? await Task.sleep(for: writeInterval)
                guard !Task.isCancelled else { return }
                await write()
                guard !Task.isCancelled else { return }
            }
            writing = nil
        }
    }

    private func writeNow() async {
        await stopWriting()
        await write()
    }

    /// Returns once no earlier write can land on top of the next one.
    private func stopWriting() async {
        let task = writing
        writing = nil
        task?.cancel()
        await task?.value
    }

    private func write() async {
        guard hasUnwrittenWords else { return }

        hasUnwrittenWords = false
        if let messageID = assistantMessageID {
            onWords(accumulatedText, messageID, true)
            await store.updateMessage(
                messageID,
                in      : conversationID,
                text    : accumulatedText,
                delivery: .responding
            )
            await keepInterrupted(messageID)
        } else if let thoughtEventID {
            await store.updateEvent(
                thoughtEventID,
                in     : conversationID,
                summary: Self.summary(ofThought: accumulatedThought)
            )
        }
        onRefresh()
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
        await endThought()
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
        await endThought()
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

    /// What the agent thinks next is another thought.
    private func endThought() async {
        guard let eventID = thoughtEventID else {
            accumulatedThought = ""
            return
        }

        let thought  = accumulatedThought
        let isBehind = hasUnwrittenWords
        thoughtEventID     = nil
        accumulatedThought = ""
        hasUnwrittenWords  = false
        await stopWriting()
        guard isBehind else { return }

        await store.updateEvent(eventID, in: conversationID, summary: Self.summary(ofThought: thought))
        onRefresh()
    }

    private static func summary(ofThought text: String) -> String {
        "Thought: \(text.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    /// The message under way is whole, or as whole as it will be: more words make another.
    private func endMessage(as delivery: MessageDelivery = .completed) async {
        guard let messageID = assistantMessageID else {
            accumulatedText = ""
            return
        }

        let text     = accumulatedText
        let isBehind = hasUnwrittenWords
        assistantMessageID = nil
        accumulatedText    = ""
        hasUnwrittenWords  = false
        onWords(text, messageID, false)
        await stopWriting()
        await store.updateMessage(
            messageID,
            in      : conversationID,
            text    : text,
            delivery: delivery
        )
        if isBehind { onRefresh() }
    }

    /// The most characters of a tool's output kept at each end, as every one of them is saved with the chat.
    private static let keptOutput = (start: 6_000, end: 6_000)

    /// What an edit changed, what a command printed, or what any tool failed with; not what a tool read, which is in the file.
    private static func detail(of call: ProviderToolCallUpdate) -> String? {
        if call.status == .completed, call.kind != .execute, let diff = call.diff { return diff }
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

    private static func formatToolSummary(_ call: ProviderToolCallUpdate) -> String {
        let baseTitle = (call.title ?? call.locations.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseTitle.isEmpty else { return "" }

        // One that failed says what it was too, as nothing before it may have.
        let gone: String? = switch call.kind {
        case .delete: past("Deleted", of: "Delete", in: baseTitle)
        case .move:   past("Moved", of: "Move", in: baseTitle)
        default:      nil
        }
        if call.status == .failed {
            return "Error: \(gone ?? baseTitle)"
        }
        let suffix = call.status == .inProgress || call.status == .pending ? "…" : ""
        switch call.kind {
        case .read, .search:
            return baseTitle.lowercased().hasPrefix("read ") ? "\(baseTitle)\(suffix)" : "Read \(baseTitle)\(suffix)"
        case .delete, .move:
            return "\(gone ?? baseTitle)\(suffix)"
        case .edit:
            return baseTitle.lowercased().hasPrefix("edited ") ? "\(baseTitle)\(suffix)" : "Edited \(baseTitle)\(suffix)"
        case .execute:
            return baseTitle.lowercased().hasPrefix("ran ") ? "\(baseTitle)\(suffix)" : "Ran \(baseTitle)\(suffix)"
        case .think:
            return "Thought: \(baseTitle)"
        default:
            return "\(baseTitle)\(suffix)"
        }
    }

    /// `Deleted a.swift` for a title that is `a.swift`, `Delete a.swift` or that already.
    private static func past(
        _ verb  : String,
        of order: String,
        in title: String
    ) -> String {
        let words = title.split(separator: " ", maxSplits: 1)
        guard words.count == 2, [verb, order].contains(where: { $0.lowercased() == words[0].lowercased() }) else { return "\(verb) \(title)" }

        return "\(verb) \(words[1])"
    }
}
#endif
