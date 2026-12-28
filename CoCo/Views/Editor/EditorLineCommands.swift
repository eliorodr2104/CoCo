#if os(macOS)
import SwiftUI

/// The end of the Edit menu: what can be done with the lines the caret is in, or those that are selected.
struct EditorLineCommands: View {

    /// Has the shortcuts the person chose.
    let services: AppServices

    /// The files of the window in front, while they are what it shows.
    @FocusedValue(\.editorSession)
    private var session

    var body: some View {
        let file = session?.active

        Button(ShortcutAction.commentLines.title) { file?.comment() }
            .keyboardShortcut(services.shortcut(for: .commentLines).keyboardShortcut)
            .disabled(file?.takesComments != true)

        Button(ShortcutAction.undoAgentChange.title) {
            guard let file else { return }

            Task { await file.undoActiveHunk() }
        }
        .keyboardShortcut(services.shortcut(for: .undoAgentChange).keyboardShortcut)
        .disabled(file?.offered.isEmpty != false)
    }
}
#endif
