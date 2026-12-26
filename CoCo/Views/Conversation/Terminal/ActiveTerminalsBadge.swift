#if os(macOS)
import SwiftUI

/// How many terminals of the chat go on out of sight, in the toolbar, and the way back to them.
struct ActiveTerminalsBadge: View {

    /// The room it takes from the chat's title, with the space after it.
    static let width: CGFloat = 108

    let sessions: [any TerminalSessionProtocol]
    /// Of the chat on screen. A terminal that was started in another folder says in which.
    let scope   : TerminalScope
    let onOpen  : (UUID) -> Void

    var body: some View {
        Group {
            if sessions.count == 1, let session = sessions.first {
                Button { onOpen(session.id) } label: { label }
                    .help("Show “\(name(of: session))”, which is still running")
            } else {
                Menu {
                    ForEach(sessions, id: \.id) { session in
                        Button(name(of: session)) { onOpen(session.id) }
                    }
                } label: {
                    label
                }
                .menuIndicator(.hidden)
                .help("Terminals that are still running")
            }
        }
        .accessibilityLabel(sessions.count == 1 ? "1 terminal running" : "\(sessions.count) terminals running")
    }

    private func name(of session: any TerminalSessionProtocol) -> String {
        guard let origin = session.origin(apartFrom: scope) else { return session.title }

        return "\(session.title) — \((origin.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath)"
    }

    private var label: some View {
        HStack(spacing: 5) {
            Image(systemName: "terminal")
                .font(.system(size: 12, weight: .medium))
            Text("\(sessions.count) running")
                .font(.system(size: 12, weight: .medium).monospacedDigit())
        }
        .fixedSize()
        .padding(.horizontal, 4)
    }
}
#endif
