import Foundation

/// ConversationWriting persists new messages and timeline events for a conversation.
///
/// Implementations own ordering (`sequence`, `localOrder`) and isolate mutable storage off the
/// main actor. Callers treat returned snapshots as immutable values.
nonisolated protocol ConversationWriting: Sendable {

    @discardableResult
    func appendMessage(
        in conversation: UUID,
        authorID       : UUID?,
        text           : String,
        createdAt      : Date,
        delivery       : MessageDelivery,
        quotes         : [MessageQuote],
        attachments    : [MessageAttachment],
        isSteered      : Bool
    ) async -> MessageSnapshot

    func updateMessage(
        _ id           : UUID,
        in conversation: UUID,
        text           : String?,
        delivery       : MessageDelivery?
    ) async

    @discardableResult
    func appendEvent(
        in conversation: UUID,
        authorID       : UUID?,
        type           : ConversationEventType,
        summary        : String,
        detail         : String?,
        timestamp      : Date,
        suggestions    : [TerminalCommandSuggestion]
    ) async -> ConversationEvent

    @discardableResult
    func appendInteraction(
        _ interaction  : AgentInteraction,
        in conversation: UUID,
        authorID       : UUID?
    ) async -> ConversationEvent

    func updateInteraction(
        _ interaction  : AgentInteraction,
        in conversation: UUID
    ) async
}

extension ConversationWriting {

    @discardableResult
    func appendMessage(
        in conversation: UUID,
        authorID       : UUID? = nil,
        text           : String,
        createdAt      : Date = Date(),
        delivery       : MessageDelivery = .completed,
        quotes         : [MessageQuote] = [],
        attachments    : [MessageAttachment] = [],
        isSteered      : Bool = false
    ) async -> MessageSnapshot {
        await appendMessage(
            in         : conversation,
            authorID   : authorID,
            text       : text,
            createdAt  : createdAt,
            delivery   : delivery,
            quotes     : quotes,
            attachments: attachments,
            isSteered  : isSteered
        )
    }

    @discardableResult
    func appendEvent(
        in conversation: UUID,
        authorID       : UUID? = nil,
        type           : ConversationEventType,
        summary        : String = "",
        detail         : String? = nil,
        timestamp      : Date = Date(),
        suggestions    : [TerminalCommandSuggestion] = []
    ) async -> ConversationEvent {
        await appendEvent(
            in         : conversation,
            authorID   : authorID,
            type       : type,
            summary    : summary,
            detail     : detail,
            timestamp  : timestamp,
            suggestions: suggestions
        )
    }
}
