import Foundation

/// Per-thread composer draft snapshot persisted and restored when switching conversations (`COCO-012`).
///
/// Stores only text, quote metadata, attachment metadata (never attachment bytes), and model selection.
nonisolated struct ThreadDraft: Sendable, Hashable, Codable {

    var text          : String
    var quote         : MessageQuote?
    var attachments   : [MessageAttachment]
    var modelSelection: ModelSelection?
    var queue         : [QueuedDraft]?
    var waitingSteered: [QueuedDraft]?

    private enum CodingKeys: String, CodingKey {
        case text
        case quote
        case attachments
        case modelSelection
        case queue
        case waitingSteered
    }

    init(
        text          : String = "",
        quote         : MessageQuote? = nil,
        attachments   : [MessageAttachment] = [],
        modelSelection: ModelSelection? = nil,
        queue         : [QueuedDraft]? = nil,
        waitingSteered: [QueuedDraft]? = nil
    ) {
        self.text           = text
        self.quote          = quote
        self.attachments    = attachments
        self.modelSelection = modelSelection
        self.queue          = (queue?.isEmpty == false) ? queue : nil
        self.waitingSteered = (waitingSteered?.isEmpty == false) ? waitingSteered : nil
    }

    init(from decoder: any Decoder) throws {
        let container       = try decoder.container(keyedBy: CodingKeys.self)
        self.text           = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        self.quote          = try container.decodeIfPresent(MessageQuote.self, forKey: .quote)
        self.attachments    = try container.decodeIfPresent([MessageAttachment].self, forKey: .attachments) ?? []
        self.modelSelection = try container.decodeIfPresent(ModelSelection.self, forKey: .modelSelection)
        let decodedQueue    = try container.decodeIfPresent([QueuedDraft].self, forKey: .queue)
        let decodedSteered  = try container.decodeIfPresent([QueuedDraft].self, forKey: .waitingSteered)
        self.queue          = (decodedQueue?.isEmpty == false) ? decodedQueue : nil
        self.waitingSteered = (decodedSteered?.isEmpty == false) ? decodedSteered : nil
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        try container.encodeIfPresent(quote, forKey: .quote)
        try container.encode(attachments, forKey: .attachments)
        try container.encodeIfPresent(modelSelection, forKey: .modelSelection)
        if let queue, !queue.isEmpty {
            try container.encode(queue, forKey: .queue)
        }
        if let waitingSteered, !waitingSteered.isEmpty {
            try container.encode(waitingSteered, forKey: .waitingSteered)
        }
    }

    var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || quote != nil
            || !attachments.isEmpty
    }

    var isEmpty: Bool {
        !hasContent
            && modelSelection == nil
            && (queue?.isEmpty ?? true)
            && (waitingSteered?.isEmpty ?? true)
    }
}
