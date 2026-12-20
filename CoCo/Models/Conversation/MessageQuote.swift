import Foundation

/// A snapshot of the message a reply quotes, captured when the reply starts.
nonisolated struct MessageQuote: Codable, Sendable, Hashable {

    let messageID: UUID
    let authorID: UUID?
    let text: String

    init(
        messageID: UUID,
        authorID: UUID?,
        text: String
    ) {
        self.messageID = messageID
        self.authorID = authorID
        self.text = text
    }

    var isFromPerson: Bool { authorID == nil }

    /// The first non-empty line, trimmed for display in the composer strip.
    var excerpt: String {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
    }
}
