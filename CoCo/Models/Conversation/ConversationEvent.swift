import Foundation

/// Event types projected into the transcript alongside messages.
nonisolated enum ConversationEventType: String, Sendable, Hashable, Codable {
    case executionStarted
    case executionCompleted
    case executionStopped
    case executionFailed
    case toolStarted
    case toolCompleted
    case toolFailed
    case contextCompacted
    case contextCompactedAutomatically
    case contextFreshStart
    case interaction
    /// Another agent goes on with the chat.
    case providerChanged
    /// The agent's plan, whose steps are the event's summary (`PlanStep.written`).
    case planUpdated
    /// What an `AgentNotice` says.
    case notice

    /// Whether a turn starts or ends with it.
    var isTurnEdge: Bool {
        switch self {
        case .executionStarted, .executionCompleted, .executionStopped, .executionFailed: true
        default: false
        }
    }
}

/// Immutable timeline event belonging to a conversation.
nonisolated struct ConversationEvent: Sendable, Hashable, Identifiable {

    let id: UUID
    let conversationID: UUID
    let authorID: UUID?
    let timestamp: Date
    let localOrder: Int
    let type: ConversationEventType
    let summary: String
    let detail: String?
    let interaction: AgentInteraction?
    let suggestions: [TerminalCommandSuggestion]
    let handoff: ProviderHandoff?

    init(
        id: UUID = UUID(),
        conversationID: UUID,
        authorID: UUID? = nil,
        timestamp: Date = Date(),
        localOrder: Int = 0,
        type: ConversationEventType,
        summary: String = "",
        detail: String? = nil,
        interaction: AgentInteraction? = nil,
        suggestions: [TerminalCommandSuggestion] = [],
        handoff: ProviderHandoff? = nil
    ) {
        self.id = id
        self.conversationID = conversationID
        self.authorID = authorID
        self.timestamp = timestamp
        self.localOrder = localOrder
        self.type = type
        self.summary = summary
        self.detail = detail
        self.interaction = interaction
        self.suggestions = suggestions
        self.handoff = handoff
    }
}
