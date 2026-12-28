import Foundation

/// A copy of a chat up to one of its messages, to go on from there in a chat of its own.
///
/// Everything gets a new identity and nothing of the original changes. Only what really happened is copied: a
/// turn cut before its end loses its start, so the copy neither runs on forever nor claims a time it never took.
nonisolated struct ConversationFork: Sendable {

    let messages: [MessageSnapshot]
    let events  : [ConversationEvent]

    /// Nil when `messageID` is not among `messages`.
    init?(
        messages      : [MessageSnapshot],
        events        : [ConversationEvent],
        through messageID: UUID,
        into chat     : UUID
    ) {
        let messages = messages.sorted { $0.sequence < $1.sequence }
        guard let last = messages.firstIndex(where: { $0.id == messageID }) else { return nil }

        let point = messages[last].createdAt
        let kept  = messages[...last]
        let ids   = Dictionary(uniqueKeysWithValues: kept.map { ($0.id, UUID()) })
        self.messages = kept.map { message in
            MessageSnapshot(
                id            : ids[message.id] ?? UUID(),
                conversationID: chat,
                authorID      : message.authorID,
                text          : message.text,
                createdAt     : message.createdAt,
                sequence      : message.sequence,
                delivery      : message.delivery == .responding ? .interrupted : message.delivery,
                quotes        : message.quotes.map { quote in
                    MessageQuote(
                        id       : quote.id,
                        messageID: ids[quote.messageID] ?? quote.messageID,
                        authorID : quote.authorID,
                        text     : quote.text,
                        kind     : quote.kind,
                        note     : quote.note
                    )
                },
                attachments   : message.attachments,
                isSteered     : message.isSteered
            )
        }

        let ordered = events.sorted { ($0.timestamp, $0.localOrder) < ($1.timestamp, $1.localOrder) }
        var copied  = ordered.filter { $0.timestamp <= point }
        let ends: Set<ConversationEventType> = [.executionCompleted, .executionStopped, .executionFailed]
        if let start = copied.lastIndex(where: { $0.type == .executionStarted }),
           !copied[start...].contains(where: { ends.contains($0.type) }) {
            // A reply that was the turn's last word brings the turn's end with it.
            let next = ordered.first { $0.timestamp > point }
            let isLastWord = messages[last].authorID != nil
                && (messages.indices.contains(last + 1) ? messages[last + 1].createdAt : .distantFuture) > (next?.timestamp ?? .distantFuture)
            if isLastWord, let next, ends.contains(next.type) {
                copied.append(next)
            } else {
                copied.remove(at: start)
            }
        }
        self.events = copied.map { event in
            var interaction = event.interaction.map { card in
                AgentInteraction(
                    kind       : card.kind,
                    resolution : card.resolution,
                    isCollapsed: card.isCollapsed,
                    createdAt  : card.createdAt,
                    resolvedAt : card.resolvedAt
                )
            }
            // Nobody waits for its answer in the copy.
            if interaction?.isPending == true {
                interaction?.resolution  = .cancelled
                interaction?.isCollapsed = true
            }
            return ConversationEvent(
                conversationID: chat,
                authorID      : event.authorID,
                timestamp     : event.timestamp,
                localOrder    : event.localOrder,
                type          : event.type,
                summary       : event.summary,
                detail        : event.detail,
                interaction   : interaction,
                suggestions   : event.suggestions,
                handoff       : event.handoff
            )
        }
    }

    // MARK: What the agent is told

    /// The most of the earlier chat an agent is given.
    static let historyLimit = 24_000

    /// `text` with what was said before it, for an agent that has not seen it; nil when no agent spoke yet.
    static func text(
        _ text        : String,
        after messages: [MessageSnapshot]
    ) -> String? {
        guard messages.contains(where: { !$0.isFromPerson }) else { return nil }

        var room  = historyLimit
        var lines: [String] = []
        for message in messages.reversed() {
            let words   = words(of: message)
            guard !words.isEmpty else { continue }

            let speaker = message.isFromPerson ? "User: " : "Assistant: "
            let line    = speaker + words
            guard line.count <= room else {
                // The end of a long message says more than nothing of it.
                if room > speaker.count { lines.append(speaker + "…" + words.suffix(room - speaker.count)) }
                lines.append("(What came before is left out.)")
                break
            }
            room -= line.count
            lines.append(line)
        }
        return """
        This chat goes on from an earlier one you have not seen. What was said there:

        \(lines.reversed().joined(separator: "\n\n"))

        ---

        \(text)
        """
    }

    /// What a message says, which for some is only what they comment on in files.
    private static func words(of message: MessageSnapshot) -> String {
        let comments = message.quotes.compactMap { quote in
            quote.anchor.flatMap { anchor in quote.note.map { "(On \(anchor.path), \(anchor.words)) \($0)" } }
        }
        return (comments + [message.text]).filter { !$0.isEmpty }.joined(separator: "\n")
    }
}
