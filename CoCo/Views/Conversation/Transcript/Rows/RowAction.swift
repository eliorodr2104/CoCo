import Foundation

/// Explicit actions a transcript row exposes to click, keyboard focus and VoiceOver.
nonisolated enum RowAction: Sendable, Hashable {

    case copyBlock(index: Int)
    case openLink(destination: String, block: Int, range: NSRange)
    case openQuote(index: Int)
    case openAttachment(block: Int, tile: Int)

    static func actions(in row: PreparedRow) -> [RowAction] {
        row.item.quotes.indices.map { .openQuote(index: $0) } + actions(in: row.text)
    }

    static func actions(in text: PreparedText) -> [RowAction] {
        var actions: [RowAction] = []
        for (index, block) in text.blocks.enumerated() {
            if block.isCompleteCode { actions.append(.copyBlock(index: index)) }
            if case .attachments(let shelf) = block.kind { actions += shelf.actions(block: index) }
            var open: (destination: String, range: NSRange)?
            for run in block.runs {
                if let link = run.link, let current = open, current.destination == link,
                   NSMaxRange(current.range) == run.range.location {
                    open = (link, NSUnionRange(current.range, run.range))
                    continue
                }
                if let current = open {
                    actions.append(.openLink(destination: current.destination, block: index, range: current.range))
                }
                open = run.link.map { ($0, run.range) }
            }
            if let current = open {
                actions.append(.openLink(destination: current.destination, block: index, range: current.range))
            }
        }
        return actions
    }

    static func openableURL(_ destination: String) -> URL? {
        guard let url = URL(string: destination),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto", "file"].contains(scheme) else {
            return nil
        }
        return url
    }
}
