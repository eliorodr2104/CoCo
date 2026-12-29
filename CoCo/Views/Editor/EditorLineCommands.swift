#if os(macOS)
import AppKit
import SwiftUI

/// The end of the Edit menu: what can be done with the lines the caret is in, or those that are selected, with the words
/// that are looked for, and with the size of the code.
struct EditorLineCommands: View {

    /// Has the shortcuts the person chose.
    let services: AppServices

    /// The files of the window in front, while they are what it shows.
    @FocusedValue(\.editorSession)
    private var session

    var body: some View {
        let file     = session?.active
        let isOpen   = file?.phase == .open
        let isEdited = isOpen && file?.isWritable == true

        ShortcutMenuItem(.commentLines, symbol: "text.bubble", services: services) { file?.comment() }
            .disabled(file?.takesComments != true)
        ShortcutMenuItem(.undoAgentChange, symbol: "arrow.uturn.backward", services: services) {
            guard let file else { return }

            Task { await file.undoActiveHunk() }
        }
        .disabled(file?.offered.isEmpty != false)

        Divider()

        Group {
            ShortcutMenuItem(.toggleComment, symbol: "slash.circle", services: services) {
                file?.surface?.perform(.toggleComment)
            }
            ShortcutMenuItem(.duplicateLine, symbol: "plus.square.on.square", services: services) {
                file?.surface?.perform(.duplicateLine)
            }
            ShortcutMenuItem(.moveLineUp, symbol: "arrow.up", services: services) {
                file?.surface?.perform(.moveLineUp)
            }
            ShortcutMenuItem(.moveLineDown, symbol: "arrow.down", services: services) {
                file?.surface?.perform(.moveLineDown)
            }
        }
        .disabled(!isEdited)

        Divider()

        ShortcutMenuItem(.findInFile, symbol: "magnifyingglass", services: services) { file?.search.open() }
            .disabled(!isOpen)
        Group {
            ShortcutMenuItem(.findNext, symbol: "chevron.down", services: services) { file?.search.next() }
            ShortcutMenuItem(.findPrevious, symbol: "chevron.up", services: services) { file?.search.previous() }
        }
        .disabled(file?.search.isOpen != true)
        ShortcutMenuItem(.goToLine, symbol: "arrow.right.to.line", services: services) {
            if let file { goToLine(in: file) }
        }
        .disabled(!isOpen)

        Divider()

        Group {
            ShortcutMenuItem(.increaseFontSize, symbol: "plus.magnifyingglass", services: services) {
                services.zoomEditorFont(by: 1)
            }
            ShortcutMenuItem(.decreaseFontSize, symbol: "minus.magnifyingglass", services: services) {
                services.zoomEditorFont(by: -1)
            }
            ShortcutMenuItem(.resetFontSize, symbol: "textformat.size", services: services) {
                services.zoomEditorFont(by: nil)
            }
        }
        .disabled(file == nil)
    }

    private func goToLine(in file: EditorDocument) {
        let alert = NSAlert()
        alert.messageText = ShortcutAction.goToLine.title
        alert.addButton(withTitle: "Go")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.placeholderString = "Line number"
        field.setAccessibilityLabel("Line number")
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn,
              let line = Int(field.stringValue.trimmingCharacters(in: .whitespaces)) else { return }

        file.reveal(line: line)
        file.takeKeyboard()
    }
}
#endif
