#if os(macOS)
import SwiftUI

/// The end of the File menu: saves the file that is shown and closes its tab, and closes the window where there is none.
struct EditorCommands: View {

    /// The files of the window in front, while they are what it shows.
    @FocusedValue(\.editorSession)
    private var session

    var body: some View {
        let file = session?.active

        Button("Save") {
            guard let file else { return }

            Task { await file.save() }
        }
        .keyboardShortcut("s")
        .disabled(file == nil)

        // An app of one window is given no File menu, and with it no ⌘W.
        if let file {
            Button("Close Tab") { Task { await session?.close(file.id) } }
                .keyboardShortcut("w")
            Button("Close Window", action: closeWindow)
                .keyboardShortcut("w", modifiers: [.command, .shift])
        } else {
            Button("Close", action: closeWindow)
                .keyboardShortcut("w")
        }
    }

    private func closeWindow() {
        NSApplication.shared.sendAction(#selector(NSWindow.performClose(_:)), to: nil, from: nil)
    }
}
#endif
