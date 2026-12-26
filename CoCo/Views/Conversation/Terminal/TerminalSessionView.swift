#if os(macOS)
import SwiftUI

/// A terminal in the theme's colours, wherever it is shown: on the card or in `Details`. The last one to show a session
/// has it, and its shell does not notice. Being shown is what starts a shell that was not yet.
struct TerminalSessionView: View {

    private struct Look: Equatable {
        let id    : UUID
        let theme : CoCoTheme
        let scheme: ColorScheme
    }

    /// Between the edge and the text, on the terminal's own ground.
    static let margin: CGFloat = 12

    let session  : any TerminalSessionProtocol
    /// Knows whether the terminal was just asked for, and so gets the keyboard.
    let terminals: TerminalWorkspaceModel?
    var isDocked = false
    /// Narrower than this its place is closed.
    var minimumWidth: CGFloat = 1
    /// Offered beside the reason when it could not be opened; nil where something else closes it.
    var onClose  : (() -> Void)?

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
                    message: reason,
                    action : onClose.map { ("Close", $0) }
                )
            } else {
                SettledRoom(minimumWidth: minimumWidth - Self.margin) {
                    TerminalHostView(session: session)
                        .modifier(TerminalFocus(session: session, terminals: terminals, isDocked: isDocked))
                        .onAppear { session.startIfNeeded() }
                        .accessibilityLabel("Terminal, \(session.title)")
                }
                .padding(.leading, Self.margin)
                .padding([.top, .bottom], 8)
            }
        }
        .onChange(of: Look(id: session.id, theme: theme, scheme: colorScheme), initial: true) {
            session.applyTheme(theme, appearance: colorScheme)
        }
    }
}
#endif
