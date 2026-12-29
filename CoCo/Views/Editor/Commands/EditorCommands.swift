#if os(macOS)
import AppKit
import SwiftUI

/// The end of the File menu: saves the file that is shown, closes tabs and goes between them, and closes the window where
/// there is none.
struct EditorCommands: View {

    /// Has the shortcuts the person chose.
    let services: AppServices

    /// The files of the window in front, while they are what it shows.
    @FocusedValue(\.editorSession)
    private var session

    var body: some View {
        let file = session?.active

        ShortcutMenuItem(.saveFile, symbol: "square.and.arrow.down", services: services) {
            guard let file else { return }

            Task { await file.save() }
        }
        .disabled(file == nil)

        // An app of one window is given no File menu, and with it no ⌘W.
        if let session, let file {
            ShortcutMenuItem(.closeTab, symbol: "xmark", services: services) {
                Task { await session.close(file.id) }
            }
            ShortcutMenuItem(.closeAllTabs, symbol: "xmark.square", services: services) {
                Task { await session.closeAll() }
            }
            Button(action: closeWindow) {
                Label("Close Window", systemImage: "macwindow")
                    .labelStyle(.titleAndIcon)
            }
            Divider()
            ShortcutMenuItem(.previousTab, symbol: "chevron.left", services: services) { session.choose(offset: -1) }
            ShortcutMenuItem(.nextTab, symbol: "chevron.right", services: services) { session.choose(offset: 1) }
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
