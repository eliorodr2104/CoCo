import Foundation

/// Read-only seam the transcript uses to load bounded slices of conversation history.
nonisolated protocol ConversationWindowSource: Sendable {

    func messages(
        in conversation: UUID,
        around position: Int,
        before: Int,
        after: Int
    ) async throws -> [MessageSnapshot]

    func message(_ id: UUID) async throws -> MessageSnapshot?

    /// The files of every message, in every conversation.
    func messageAttachments() async -> [MessageAttachment]

    func events(
        inConversation conversation: UUID,
        from start: Date,
        before end: Date,
        limit: Int
    ) async throws -> [ConversationEvent]
}
