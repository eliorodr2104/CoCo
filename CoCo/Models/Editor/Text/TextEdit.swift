import Foundation

/// Characters to put in the place of others.
nonisolated struct TextEdit: Sendable, Hashable {

    /// In the text before the edit, in UTF-16.
    let range: NSRange
    let text : String
}
