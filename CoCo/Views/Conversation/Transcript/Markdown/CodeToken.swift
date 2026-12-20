import Foundation

/// CodeToken is one coloured stretch of a code block: where it is, in UTF-16
/// units of the block's text, and what it is.
nonisolated struct CodeToken: Sendable, Hashable {

    enum Kind: Sendable, Hashable, CaseIterable {
        case comment
        case string
        case number
        case keyword
        case type
    }

    let range: NSRange
    let kind : Kind
}
