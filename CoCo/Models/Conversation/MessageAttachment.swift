import Foundation

/// Metadata for a file attached to a conversation message.
nonisolated struct MessageAttachment: Codable, Sendable, Hashable, Identifiable {

    let name: String
    let kind: AttachmentKind
    let byteCount: Int
    let file: String

    var id: String { file }

    init(
        name: String,
        kind: AttachmentKind,
        byteCount: Int,
        file: String
    ) {
        self.name = name
        self.kind = kind
        self.byteCount = byteCount
        self.file = file
    }

    var line: String { "📎 " + name }

    static func encoded(_ attachments: [MessageAttachment]) throws -> Data? {
        attachments.isEmpty ? nil : try JSONEncoder().encode(attachments)
    }

    static func decoded(_ data: Data?) -> [MessageAttachment] {
        data.flatMap { try? JSONDecoder().decode([MessageAttachment].self, from: $0) } ?? []
    }

    static func shown(
        _ text: String,
        attaching attachments: [MessageAttachment]
    ) -> String {
        guard !attachments.isEmpty else { return text }
        let lines = attachments.map(\.line).joined(separator: "\n")
        return text.isEmpty ? lines : text + "\n\n" + lines
    }
}
