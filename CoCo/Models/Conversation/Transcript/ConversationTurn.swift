import Foundation

/// Runtime identity and ownership token for one in-flight assistant response turn.
nonisolated struct ConversationTurn: Sendable, Hashable {

    let id                  : UUID
    let conversationID      : UUID
    let provider            : ModelProvider
    let connectionGeneration: UUID
    var sessionID           : String?

    /// When the agent received the prompt, and the model it was asked to use.
    var promptedAt: Date?
    var model     : String?

    init(
        id                  : UUID = UUID(),
        conversationID      : UUID,
        provider            : ModelProvider,
        connectionGeneration: UUID = UUID(),
        sessionID           : String? = nil
    ) {
        self.id                   = id
        self.conversationID       = conversationID
        self.provider             = provider
        self.connectionGeneration = connectionGeneration
        self.sessionID            = sessionID
    }
}
