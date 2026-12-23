#if os(macOS)
import Foundation

/// Translates streamed `ACPSessionUpdate` events into CoCo's `ConversationWriting` store so tool
/// steps, reasoning chunks, streamed replies, and final completion render natively in the transcript.
@MainActor
final class ACPTurnAdapter {

    private let store          : any ConversationWriting
    private let conversationID : UUID
    private let assistantID    : UUID
    private let onToolStarted  : () -> Void
    private let onRefresh      : () -> Void

    private var assistantMessageID: UUID?
    private var accumulatedText   = ""
    private var accumulatedThought = ""
    private var thoughtLogged     = false
    private var hasFinished       = false
    private var seenToolCallIDs   = Set<String>()
    private var startedTools      = Set<String>()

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
        switch update {
        case .agentThoughtChunk(_, let text):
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

        case .toolCall(_, let call), .toolCallUpdate(_, let call):
            if startedTools.insert(call.toolCallID).inserted {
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
                summary : summary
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
            } else {
                let created = await store.appendMessage(
                    in      : conversationID,
                    authorID: assistantID,
                    text    : accumulatedText,
                    delivery: .responding
                )
                assistantMessageID = created.id
            }
            onRefresh()

        case .turnCompleted:
            await finishIfNeeded()

        case .plan, .permissionRequested, .connectionStateChanged:
            break
        }
    }

    func finishIfNeeded() async {
        guard !hasFinished else { return }
        hasFinished = true

        if let messageID = assistantMessageID {
            await store.updateMessage(
                messageID,
                in      : conversationID,
                text    : accumulatedText,
                delivery: .completed
            )
        }
        _ = await store.appendEvent(
            in      : conversationID,
            authorID: assistantID,
            type    : .executionCompleted
        )
        onRefresh()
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
