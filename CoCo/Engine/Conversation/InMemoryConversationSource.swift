import Foundation

/// InMemoryConversationSource stores messages and events in memory for previews, tests, and local bootstrapping.
actor InMemoryConversationSource: ConversationWindowSource, ConversationWriting {

    private var messagesByConversation: [UUID: [MessageSnapshot]] = [:]
    private var eventsByConversation: [UUID: [ConversationEvent]] = [:]
    /// Deleted conversations: a turn that was stopped with one may still write its last event.
    private var removed: Set<UUID> = []
    private var onMutation: (@Sendable () -> Void)?
    /// Told of every message as it is written, whoever wrote it.
    private let onMessage: (@Sendable (_ conversation: UUID, _ date: Date) -> Void)?

    init(
        messages: [UUID: [MessageSnapshot]] = [:],
        events: [UUID: [ConversationEvent]] = [:],
        onMutation: (@Sendable () -> Void)? = nil,
        onMessage: (@Sendable (_ conversation: UUID, _ date: Date) -> Void)? = nil
    ) {
        self.messagesByConversation = messages
        self.eventsByConversation = events
        self.onMutation = onMutation
        self.onMessage = onMessage
    }

    func setOnMutation(_ handler: (@Sendable () -> Void)?) {
        onMutation = handler
    }

    func exportState() -> (messages: [UUID: [MessageSnapshot]], events: [UUID: [ConversationEvent]]) {
        (
            messagesByConversation.filter { !removed.contains($0.key) },
            eventsByConversation.filter { !removed.contains($0.key) }
        )
    }

    /// Forgets `conversation` for good; what is written to it later is never exported.
    func removeConversation(_ conversation: UUID) {
        removed.insert(conversation)
        messagesByConversation[conversation] = nil
        eventsByConversation[conversation]   = nil
        onMutation?()
    }

    func restoreState(
        messages: [UUID: [MessageSnapshot]],
        events: [UUID: [ConversationEvent]]
    ) {
        messagesByConversation = messages
        eventsByConversation = events
    }

    func messages(
        in conversation: UUID,
        around position: Int,
        before: Int,
        after: Int
    ) async throws -> [MessageSnapshot] {
        let all = (messagesByConversation[conversation] ?? [])
            .sorted { $0.sequence < $1.sequence }
        guard !all.isEmpty else { return [] }

        let lower = all.filter { $0.sequence < position }
        let upper = all.filter { $0.sequence >= position }
        let leading = before > 0 ? Array(lower.suffix(before)) : []
        let trailing = after > 0 ? Array(upper.prefix(after)) : []
        return leading + trailing
    }

    func message(_ id: UUID) async throws -> MessageSnapshot? {
        for list in messagesByConversation.values {
            if let match = list.first(where: { $0.id == id }) {
                return match
            }
        }
        return nil
    }

    func messageAttachments() async -> [MessageAttachment] {
        messagesByConversation.values.joined().flatMap(\.attachments)
    }

    func events(
        inConversation conversation: UUID,
        from start: Date,
        before end: Date,
        limit: Int
    ) async throws -> [ConversationEvent] {
        guard limit > 0 else { return [] }
        let filtered = (eventsByConversation[conversation] ?? [])
            .filter { $0.timestamp >= start && $0.timestamp < end }
            .sorted {
                if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
                return $0.localOrder < $1.localOrder
            }
        return Array(filtered.suffix(limit))
    }

    @discardableResult
    func appendMessage(
        in conversation: UUID,
        authorID: UUID? = nil,
        text: String,
        createdAt: Date = Date(),
        delivery: MessageDelivery = .completed,
        quotes: [MessageQuote] = [],
        attachments: [MessageAttachment] = [],
        isSteered: Bool = false
    ) -> MessageSnapshot {
        var list = messagesByConversation[conversation] ?? []
        let nextSequence = (list.map(\.sequence).max() ?? 0) + 1
        let message = MessageSnapshot(
            conversationID: conversation,
            authorID: authorID,
            text: text,
            createdAt: createdAt,
            sequence: nextSequence,
            delivery: delivery,
            quotes: quotes,
            attachments: attachments,
            isSteered: isSteered
        )
        list.append(message)
        messagesByConversation[conversation] = list
        onMutation?()
        onMessage?(conversation, createdAt)
        return message
    }

    func updateMessage(
        _ id: UUID,
        in conversation: UUID,
        text: String? = nil,
        delivery: MessageDelivery? = nil
    ) {
        guard var list = messagesByConversation[conversation],
              let index = list.firstIndex(where: { $0.id == id }) else { return }
        let existing = list[index]
        list[index] = MessageSnapshot(
            id: existing.id,
            conversationID: existing.conversationID,
            authorID: existing.authorID,
            text: text ?? existing.text,
            createdAt: existing.createdAt,
            sequence: existing.sequence,
            delivery: delivery ?? existing.delivery,
            quotes: existing.quotes,
            attachments: existing.attachments,
            isSteered: existing.isSteered
        )
        messagesByConversation[conversation] = list
        onMutation?()
    }

    @discardableResult
    func appendEvent(
        in conversation: UUID,
        authorID: UUID? = nil,
        type: ConversationEventType,
        summary: String = "",
        detail: String? = nil,
        timestamp: Date = Date(),
        suggestions: [TerminalCommandSuggestion] = []
    ) -> ConversationEvent {
        var list = eventsByConversation[conversation] ?? []
        let nextOrder = (list.map(\.localOrder).max() ?? 0) + 1
        let event = ConversationEvent(
            conversationID: conversation,
            authorID: authorID,
            timestamp: timestamp,
            localOrder: nextOrder,
            type: type,
            summary: summary,
            detail: detail,
            suggestions: suggestions
        )
        list.append(event)
        eventsByConversation[conversation] = list
        onMutation?()
        return event
    }

    @discardableResult
    func appendInteraction(
        _ interaction: AgentInteraction,
        in conversation: UUID,
        authorID: UUID? = nil
    ) -> ConversationEvent {
        var list = eventsByConversation[conversation] ?? []
        let nextOrder = (list.map(\.localOrder).max() ?? 0) + 1
        let event = ConversationEvent(
            conversationID: conversation,
            authorID: authorID,
            timestamp: interaction.createdAt,
            localOrder: nextOrder,
            type: .interaction,
            summary: interaction.compactSummary,
            detail: interaction.detailText,
            interaction: interaction
        )
        list.append(event)
        eventsByConversation[conversation] = list
        onMutation?()
        return event
    }

    func appendHandoff(
        _ handoff: ProviderHandoff,
        in conversation: UUID,
        at date: Date
    ) {
        var list = eventsByConversation[conversation] ?? []
        list.append(
            ConversationEvent(
                conversationID: conversation,
                timestamp: date,
                localOrder: (list.map(\.localOrder).max() ?? 0) + 1,
                type: .providerChanged,
                handoff: handoff
            )
        )
        eventsByConversation[conversation] = list
        onMutation?()
    }

    func updateEvent(
        _ id: UUID,
        in conversation: UUID,
        summary: String
    ) {
        rewriteEvent(id, in: conversation, summary: { _ in summary }, detail: { $0 })
    }

    func updateEvent(
        _ id: UUID,
        in conversation: UUID,
        detail: String?
    ) {
        rewriteEvent(id, in: conversation, summary: { $0 }, detail: { _ in detail })
    }

    private func rewriteEvent(
        _ id: UUID,
        in conversation: UUID,
        summary: (String) -> String,
        detail: (String?) -> String?
    ) {
        guard let index = eventsByConversation[conversation]?.lastIndex(where: { $0.id == id }),
              let existing = eventsByConversation[conversation]?[index] else { return }

        eventsByConversation[conversation]?[index] = ConversationEvent(
            id: existing.id,
            conversationID: existing.conversationID,
            authorID: existing.authorID,
            timestamp: existing.timestamp,
            localOrder: existing.localOrder,
            type: existing.type,
            summary: summary(existing.summary),
            detail: detail(existing.detail),
            interaction: existing.interaction,
            suggestions: existing.suggestions,
            handoff: existing.handoff
        )
        onMutation?()
    }

    func updateInteraction(
        _ interaction: AgentInteraction,
        in conversation: UUID
    ) {
        guard var list = eventsByConversation[conversation],
              let index = list.firstIndex(where: { $0.interaction?.id == interaction.id }) else {
            return
        }
        let existing = list[index]
        list[index] = ConversationEvent(
            id: existing.id,
            conversationID: existing.conversationID,
            authorID: existing.authorID,
            timestamp: existing.timestamp,
            localOrder: existing.localOrder,
            type: .interaction,
            summary: interaction.compactSummary,
            detail: interaction.detailText,
            interaction: interaction
        )
        eventsByConversation[conversation] = list
        onMutation?()
    }

    func fork(
        _ conversation: UUID,
        through messageID: UUID,
        into copy: UUID
    ) -> [AgentInteraction]? {
        guard let fork = ConversationFork(
            messages: messagesByConversation[conversation] ?? [],
            events: eventsByConversation[conversation] ?? [],
            through: messageID,
            into: copy
        ) else { return nil }

        messagesByConversation[copy] = fork.messages
        eventsByConversation[copy] = fork.events
        onMutation?()
        return fork.events.compactMap(\.interaction)
    }
}
