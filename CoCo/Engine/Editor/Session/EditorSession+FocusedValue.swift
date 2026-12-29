#if os(macOS)
import SwiftUI

extension FocusedValues {

    /// The files of the window that has the keyboard, while they are what it shows.
    @Entry var editorSession: EditorSession?
}
#endif
