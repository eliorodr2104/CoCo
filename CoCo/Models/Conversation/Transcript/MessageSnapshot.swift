import Foundation

/// Immutable copy of a conversation message passed to the transcript pipeline.
nonisolated struct MessageSnapshot: Sendable, Hashable, Identifiable {

    let id: UUID
    let conversationID: UUID
    let authorID: UUID?
    let text: String
    let createdAt: Date
    let sequence: Int
    let delivery: MessageDelivery
    let quotes: [MessageQuote]
    let attachments: [MessageAttachment]
    let isSteered: Bool

    var isFromPerson: Bool { authorID == nil }

    init(
        id: UUID = UUID(),
        conversationID: UUID,
        authorID: UUID? = nil,
        text: String,
        createdAt: Date = Date(),
        sequence: Int,
        delivery: MessageDelivery = .completed,
        quotes: [MessageQuote] = [],
        attachments: [MessageAttachment] = [],
        isSteered: Bool = false
    ) {
        self.id = id
        self.conversationID = conversationID
        self.authorID = authorID
        self.text = text
        self.createdAt = createdAt
        self.sequence = sequence
        self.delivery = delivery
        self.quotes = quotes
        self.attachments = attachments
        self.isSteered = isSteered
    }
}
