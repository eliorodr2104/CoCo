#if os(macOS)
import SwiftUI

/// What is on the terminal's glass: a session under its header, or why there is none.
struct TerminalCardView: View {

    /// Taller than this it hides the chat it is about.
    static let maximumHeight: CGFloat = 360

    let card     : TerminalWorkspaceModel.Card
    let terminals: TerminalWorkspaceModel
    /// It is in `Details` now, which have to be there.
    let onDocked : () -> Void
    /// Links the project to its folder; nil when there is no project.
    let onChooseFolder: (() -> Void)?
    let onClose  : () -> Void

    var body: some View {
        switch card {
        case .session(let id):
            if let session = terminals.session(id) {
                VStack(spacing: 0) {
                    TerminalCardHeader(
                        session: session,
                        onDock : {
                            terminals.dockCardSession(id)
                            onDocked()
                        },
                        onEnd  : { Task { await terminals.terminateSession(id) } },
                        onClose: onClose
                    )
                    TerminalSessionView(session: session, terminals: terminals)
                }
                .frame(maxHeight: Self.maximumHeight)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Terminal")
            }
        case .missingFolder(let command, let folder):
            TerminalMissingFolderView(command: command, folder: folder, onChooseFolder: onChooseFolder, onClose: onClose)
        }
    }
}
#endif
