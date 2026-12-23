import Foundation

/// The usage history as it leaves CoCo: the same daily counts, each saying where it comes from.
nonisolated struct UsageExport: Sendable, Codable {

    enum Source: String, Sendable, Codable {

        case coco
        case imported
    }

    struct Row: Sendable, Codable {

        let source: Source
        let count : UsageDay

        init(source: Source, count: UsageDay) {
            self.source = source
            self.count  = count
        }

        private enum CodingKeys: CodingKey {

            case source
        }

        // One flat object per row, easier to read elsewhere.
        init(from decoder: any Decoder) throws {
            source = try decoder.container(keyedBy: CodingKeys.self).decode(Source.self, forKey: .source)
            count  = try UsageDay(from: decoder)
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(source, forKey: .source)
            try count.encode(to: encoder)
        }
    }

    let exportedAt: Date
    let days      : [Row]

    init(own: [UsageDay], imported: [UsageDay], at date: Date = .now) {
        exportedAt = date
        days = own.map { Row(source: .coco, count: $0) } + imported.map { Row(source: .imported, count: $0) }
    }

    func json() throws(UsageError) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting     = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            return try encoder.encode(self)
        } catch {
            throw .failed(error)
        }
    }
}
