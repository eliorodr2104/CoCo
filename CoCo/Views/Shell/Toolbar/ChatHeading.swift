#if os(macOS)
import Foundation

/// What the toolbar says of the chat on screen.
struct ChatHeading {

    /// Nil for a chat not begun yet.
    let id            : UUID?
    let title         : String
    let project       : String
    let git           : GitSummary?
    let onRename      : ((String) -> Void)?
    /// Nil once the project has its folder.
    let onChooseFolder: (() -> Void)?
}
#endif
