#if os(macOS)
import SwiftUI

/// What the middle of the window has beside it, for `Details` to show in the first of their tabs.
struct InspectorBeside {

    let tab    : InspectorTab
    let name   : String
    let help   : String
    /// Of a file, for its icon.
    var fileExtension: String?
    let content: AnyView
    /// Nil for one that stays for as long as the middle is as it is.
    let onClose: (() -> Void)?
}
#endif
