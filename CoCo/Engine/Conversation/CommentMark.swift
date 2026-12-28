import Foundation

/// What tells the comments of one message apart, as in `[#3f9a]`: the message has it beside each, and the agent begins what
/// it says about one with it.
nonisolated enum CommentMark {

    /// How each is marked. A comment that goes alone needs no mark.
    static func marks(of quotes: [MessageQuote]) -> [UUID: String] {
        let ids = quotes.filter { $0.anchor != nil }.map(\.id)
        return ids.count > 1 ? marks(of: ids) : [:]
    }

    /// The start of each id, as long as it takes for them to differ.
    static func marks(of ids: [UUID]) -> [UUID: String] {
        let names  = ids.map { $0.uuidString.lowercased().replacingOccurrences(of: "-", with: "") }
        let length = (4..<32).first { length in Set(names.map { $0.prefix(length) }).count == names.count } ?? 32
        return Dictionary(zip(ids, names.map { String($0.prefix(length)) }), uniquingKeysWith: { first, _ in first })
    }

    static func written(_ mark: String) -> String { "[#\(mark)]" }
}
