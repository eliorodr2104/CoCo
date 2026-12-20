import Foundation

/// A message held in the composer queue while a response is running.
nonisolated struct QueuedDraft: Sendable, Hashable, Codable, Identifiable {

    let id            : UUID
    let text          : String
    let attachments   : [MessageAttachment]
    let quote         : MessageQuote?
    let modelSelection: ModelSelection?

    init(
        id            : UUID = UUID(),
        text          : String,
        attachments   : [MessageAttachment] = [],
        quote         : MessageQuote? = nil,
        modelSelection: ModelSelection? = nil
    ) {
        self.id             = id
        self.text           = text
        self.attachments    = attachments
        self.quote          = quote
        self.modelSelection = modelSelection
    }

    /// First non-empty line, or an attachment label when there is no text.
    var stripExcerpt: String {
        if let first = text.split(whereSeparator: \.isNewline)
            .map({ $0.trimmingCharacters(in: .whitespaces) })
            .first(where: { !$0.isEmpty }) {
            return first
        }
        return attachments.first?.line ?? ""
    }
}
