#if os(macOS)
import SwiftUI

/// What the terminal on the card is doing, and what can be done with it.
struct TerminalCardHeader: View {

    static let height: CGFloat = 44

    let session: any TerminalSessionProtocol
    let onDock : () -> Void
    let onEnd  : () -> Void
    let onClose: () -> Void

    private var folder: String {
        (session.cwd.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
    }

    var body: some View {
        let state = session.state

        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(state.color)
                    .frame(width: 7, height: 7)
                Text(session.title)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .truncationMode(.tail)
                Text(folder)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .truncationMode(.head)
                    .help(folder)
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(session.title), \(state.title), in \(folder)")

            Spacer(minLength: 8)

            Text(state.title)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityHidden(true)

            HStack(spacing: 0) {
                if session.isInteractive {
                    GlyphButton(symbol: "stop.fill", label: "Stop", help: "Stop the command (⌃C)", action: session.sendInterrupt)
                    more
                }
                GlyphButton(
                    symbol: "sidebar.trailing",
                    label : "Open in Details",
                    help  : "Open in Details, as it is",
                    action: onDock
                )
                GlyphButton(
                    symbol: "xmark",
                    label : "Close",
                    help  : session.hasExited ? "Close" : "Close. The terminal keeps running in the background",
                    action: onClose
                )
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 9)
        .frame(height: Self.height)
    }

    /// For a command that does not listen to Control-C.
    private var more: some View {
        Menu {
            Button("End Terminal", systemImage: "xmark.octagon", role: .destructive, action: onEnd)
                .menuIcons()
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("End the terminal and everything it runs")
        .accessibilityLabel("More")
    }
}
#endif
