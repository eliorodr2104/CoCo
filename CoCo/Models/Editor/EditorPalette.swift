import SwiftUI

/// The colours of the editor. Plain values, as the terminal's are.
nonisolated struct EditorPalette: Sendable, Hashable {

    let text       : Color.Resolved
    let ground     : Color.Resolved
    let caret      : Color.Resolved
    /// Under the line the caret is in.
    let currentLine: Color.Resolved
    let selection  : Color.Resolved
    /// Of all that is not just text.
    let syntax     : [CodeToken.Kind: Color.Resolved]
}
