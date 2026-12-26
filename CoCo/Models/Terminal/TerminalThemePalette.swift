import SwiftUI

/// The colours of a terminal. Plain values: reading one asks nothing of the asset catalog.
nonisolated struct TerminalThemePalette: Sendable, Hashable {

    let foreground   : Color.Resolved
    let background   : Color.Resolved
    let cursor       : Color.Resolved
    /// The letter under a block cursor.
    let cursorText   : Color.Resolved
    let selection    : Color.Resolved
    let selectionText: Color.Resolved
    /// The 8 colours programs ask for by number, then their bright forms.
    let ansi         : [Color.Resolved]
}
