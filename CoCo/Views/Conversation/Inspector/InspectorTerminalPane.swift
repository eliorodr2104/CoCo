#if os(macOS)
import SwiftUI

/// A docked terminal in `Details`, on all of the room under the tabs. Its shell says itself where it is; only one that
/// ended badly is told of, in a corner. This is made only for the tab that is looked at.
struct InspectorTerminalPane: View {

    let session  : any TerminalSessionProtocol
    let terminals: TerminalWorkspaceModel?
    /// Nil when it can not be closed from here.
    let onClose  : (() -> Void)?

    var body: some View {
        TerminalSessionView(
            session     : session,
            terminals   : terminals,
            isDocked    : true,
            minimumWidth: ChatInspector.minimumWidth,
            onClose     : onClose
        )
        .overlay(alignment: .bottomTrailing) {
            if let code = session.exitCode, code != 0 { ending }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Terminal")
    }

    private var ending: some View {
        HStack(spacing: 2) {
            Text(TerminalStatusMark.words(for: session.state))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if let onClose {
                GlyphButton(symbol: "xmark", label: "Close this terminal", help: "Close this terminal", action: onClose)
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, onClose == nil ? 11 : 2)
        .frame(height: 26)
        .background(.regularMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.primary.opacity(0.1)) }
        .padding(12)
    }
}
#endif
