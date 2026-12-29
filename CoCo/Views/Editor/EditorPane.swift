#if os(macOS)
import SwiftUI

/// The project's files in the middle of the window: a tab for each that is open, and the text of one of them.
struct EditorPane: View {

    let editor: EditorWorkspace
    /// Links the project to its folder, or adds the first project.
    let onChooseFolder: () -> Void
    /// Opens a file in the app the system has for it.
    let onOpen        : (URL) -> Void
    let onReveal      : (URL) -> Void
    /// Whether the keyboard is free for the search there is while no file is open.
    var isKeyboardFree: () -> Bool = { true }

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        VStack(spacing: 0) {
            if let session = editor.session {
                // There also without a file, when it has no height, to go as it came. That of another project is there at once.
                EditorTabBar(session: session, onReveal: onReveal)
                    .id(ObjectIdentifier(session))
                if let document = session.active {
                    EditorDocumentView(document: document, onOpen: onOpen)
                        .id(document.id)
                } else if session.tree.phase == .missing {
                    noFolder(title: "Project folder not found", message: "It was moved, renamed or deleted")
                } else {
                    EditorQuickOpen(session: session, onOpen: onOpen, isKeyboardFree: isKeyboardFree)
                        .id(ObjectIdentifier(session))
                        // Gone at once: it would take half of the pane from the file that comes.
                        .transition(.asymmetric(
                            insertion: .opacity.animation(reducesMotion ? nil : .easeOut(duration: 0.16)),
                            removal  : .identity
                        ))
                }
            } else {
                noFolder(title: "No project folder", message: "Choose one to see its files and to edit them")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(EditorLeavingAlert(session: editor.session))
    }

    private func noFolder(title: String, message: String) -> some View {
        InspectorNote(symbol: "folder", title: title, message: message, action: ("Choose Folder…", onChooseFolder))
    }
}
#endif
