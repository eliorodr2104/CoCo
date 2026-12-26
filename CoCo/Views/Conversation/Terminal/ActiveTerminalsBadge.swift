#if os(macOS)
import SwiftUI

/// How many terminals of the chat go on out of sight, in the toolbar, and the way back to them.
struct ActiveTerminalsBadge: View {

    /// The room it takes from the chat's title, with the space after it.
    static let width: CGFloat = 108

    let sessions: [any TerminalSessionProtocol]
    let onOpen  : (UUID) -> Void

    var body: some View {
        Group {
            if sessions.count == 1, let session = sessions.first {
                Button { onOpen(session.id) } label: { label }
                    .help("Show “\(session.title)”, which is still running")
            } else {
                Menu {
                    ForEach(sessions, id: \.id) { session in
                        Button(session.title) { onOpen(session.id) }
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
