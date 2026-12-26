#if os(macOS)
import AppKit
import SwiftUI

/// A terminal in the theme's colours, wherever it is shown: on the card or in `Details`. The last one to show a session
/// has it, and its shell does not notice.
struct TerminalSessionView: View {

    private struct Look: Equatable {
        let id    : UUID
        let theme : CoCoTheme
        let scheme: ColorScheme
    }

    let session  : any TerminalSessionProtocol
    let terminals: TerminalWorkspaceModel

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        ZStack {
            Color(theme.groundColorName)
            if case .failed(let reason) = session.state {
                InspectorNote(
                    symbol : "exclamationmark.triangle",
                    title  : "Can’t open the terminal",
                    message: reason
                )
            } else {
                TerminalHostView(session: session)
                    .padding(.leading, 12)
                    .padding([.top, .bottom], 8)
                    .accessibilityLabel("Terminal, \(session.title)")
            }
        }
        .onChange(of: Look(id: session.id, theme: theme, scheme: colorScheme), initial: true) {
            session.applyTheme(theme, appearance: colorScheme)
        }
        .task(id: session.id) {
            await focus()
        }
    }

    /// Gives the keyboard to a terminal that was just asked for. Its view gets to the window a moment after this one.
    private func focus() async {
        guard terminals.takeFocusRequest(for: session.id) else { return }

        for _ in 0 ..< 30 where !Task.isCancelled {
            if session.isAttached {
                let view = session.attachHostView()
                if let window = view.window {
                    window.makeFirstResponder(view)
                    return
                }
            }
            try? await Task.sleep(for: .milliseconds(16))
        }
    }
}
#endif
