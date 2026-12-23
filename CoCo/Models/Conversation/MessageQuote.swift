import Foundation

/// A passage of an earlier message that a new one refers to, with what the person wants to say about it.
nonisolated struct MessageQuote: Codable, Sendable, Hashable, Identifiable {

    let id       : UUID
    let messageID: UUID
    let authorID : UUID?
    let text     : String
    /// The person's own words about the passage. Never blank: that is no note.
    private(set) var note: String?

    init(
        id       : UUID = UUID(),
        messageID: UUID,
        authorID : UUID?,
        text     : String,
        note     : String? = nil
    ) {
        self.id        = id
        self.messageID = messageID
        self.authorID  = authorID
        self.text      = text
        self.note      = Self.cleaned(note)
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        messageID     = try container.decode(UUID.self, forKey: .messageID)
        // Saved before a message could have several: alone in its message, so the same id each time will do.
        id            = try container.decodeIfPresent(UUID.self, forKey: .id) ?? messageID
        authorID      = try container.decodeIfPresent(UUID.self, forKey: .authorID)
        text          = try container.decode(String.self, forKey: .text)
        note          = Self.cleaned(try container.decodeIfPresent(String.self, forKey: .note))
    }

    var isFromPerson: Bool { authorID == nil }

    /// The first non-empty line, trimmed, for rows with room for one.
    var excerpt: String {
        text.firstWrittenLine ?? ""
    }

    func with(note: String?) -> MessageQuote {
        var copy  = self
        copy.note = Self.cleaned(note)
        return copy
    }

    private static func cleaned(_ note: String?) -> String? {
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Saved messages and drafts

    private enum SavedKeys: String, CodingKey {
        case quotes
        case quote
    }

    /// The quotes of a saved message or draft, which had at most one, under another key, at first.
    static func saved(in decoder: any Decoder) throws -> [MessageQuote] {
        let container = try decoder.container(keyedBy: SavedKeys.self)
        if let quotes = try container.decodeIfPresent([MessageQuote].self, forKey: .quotes) {
            return quotes
        }
        return try container.decodeIfPresent(MessageQuote.self, forKey: .quote).map { [$0] } ?? []
    }
}

nonisolated extension [MessageQuote] {

    /// At least one says something by itself, so a message needs no other words.
    var hasNotes: Bool {
        contains { $0.note != nil }
    }
}
