import Foundation

/// A message held in the composer queue while a response is running.
nonisolated struct QueuedDraft: Sendable, Hashable, Codable, Identifiable {

    let id            : UUID
    let text          : String
    let attachments   : [MessageAttachment]
    let quotes        : [MessageQuote]
    let modelSelection: ModelSelection?

    init(
        id            : UUID = UUID(),
        text          : String,
        attachments   : [MessageAttachment] = [],
        quotes        : [MessageQuote] = [],
        modelSelection: ModelSelection? = nil
    ) {
        self.id             = id
        self.text           = text
        self.attachments    = attachments
        self.quotes         = quotes
        self.modelSelection = modelSelection
    }

    init(from decoder: any Decoder) throws {
        let container  = try decoder.container(keyedBy: CodingKeys.self)
        id             = try container.decode(UUID.self, forKey: .id)
        text           = try container.decode(String.self, forKey: .text)
        attachments    = try container.decode([MessageAttachment].self, forKey: .attachments)
        quotes         = try MessageQuote.saved(in: decoder)
        modelSelection = try container.decodeIfPresent(ModelSelection.self, forKey: .modelSelection)
    }

    func with(quotes: [MessageQuote]) -> QueuedDraft {
        QueuedDraft(id: id, text: text, attachments: attachments, quotes: quotes, modelSelection: modelSelection)
    }

    /// The first line written, in the text or else in a note, or a file's name.
    var stripExcerpt: String {
        text.firstWrittenLine
            ?? quotes.lazy.compactMap(\.note).first?.firstWrittenLine
            ?? attachments.first?.line
            ?? ""
    }
}
