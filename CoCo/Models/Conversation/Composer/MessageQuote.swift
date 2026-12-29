import Foundation

/// A passage of an earlier message that a new one refers to, with what the person wants to say about it. It can
/// also be a piece of what the agent did: a step that failed, a command, what it printed, some code. Or it is no part of
/// the chat at all, but some lines of a file.
nonisolated struct MessageQuote: Codable, Sendable, Hashable, Identifiable {

    enum Kind: Codable, Sendable, Hashable {
        case passage
        /// A step that failed, whole: `title` is its command or what it was at.
        case failure(title: String, exitCode: Int?)
        case command
        case output
        case code(language: String?, file: String?)
        /// Words of a message, dragged into another rather than quoted.
        case excerpt
        /// Lines of a file, commented on in the editor.
        case comment(CodeAnchor)
    }

    let id       : UUID
    /// The message, or the tool line, it is from. A comment on a file has its own id here.
    let messageID: UUID
    let authorID : UUID?
    let text     : String
    let kind     : Kind
    /// The person's own words about the passage. Never blank: that is no note.
    private(set) var note: String?

    init(
        id       : UUID = UUID(),
        messageID: UUID,
        authorID : UUID?,
        text     : String,
        kind     : Kind = .passage,
        note     : String? = nil
    ) {
        self.id        = id
        self.messageID = messageID
        self.authorID  = authorID
        self.text      = text
        self.kind      = kind
        self.note      = Self.cleaned(note)
    }

    /// What the person says about some lines of a file.
    init(
        id       : UUID,
        on code  : String,
        at anchor: CodeAnchor,
        note     : String?
    ) {
        self.init(id: id, messageID: id, authorID: nil, text: code, kind: .comment(anchor), note: note)
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        messageID     = try container.decode(UUID.self, forKey: .messageID)
        // Saved before a message could have several: alone in its message, so the same id each time will do.
        id            = try container.decodeIfPresent(UUID.self, forKey: .id) ?? messageID
        authorID      = try container.decodeIfPresent(UUID.self, forKey: .authorID)
        text          = try container.decode(String.self, forKey: .text)
        kind          = try container.decodeIfPresent(Kind.self, forKey: .kind) ?? .passage
        note          = Self.cleaned(try container.decodeIfPresent(String.self, forKey: .note))
    }

    var isFromPerson: Bool { authorID == nil }

    /// The first non-empty line, trimmed, for rows with room for one.
    var excerpt: String {
        if case .failure(let title, let exitCode) = kind {
            return title + (exitCode.map { " · exit code \($0)" } ?? "")
        }
        return text.firstWrittenLine ?? ""
    }

    var isFailure: Bool {
        if case .failure = kind { true } else { false }
    }

    /// The lines it is about, if those are of a file.
    var anchor: CodeAnchor? {
        if case .comment(let anchor) = kind { anchor } else { nil }
    }

    /// Whether it stands among the words of the message being written (`PromptPieces`), and is not about it as a
    /// quoted passage, a comment or a whole failure is.
    var isBlock: Bool {
        switch kind {
        case .passage, .failure, .comment:       false
        case .command, .output, .code, .excerpt: true
        }
    }

    /// Whether it says the same as `other`, whatever is written about either.
    func isSame(as other: MessageQuote) -> Bool {
        messageID == other.messageID && text == other.text && isFailure == other.isFailure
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
