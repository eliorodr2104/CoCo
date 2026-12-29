#if os(macOS)
import SwiftUI

/// Last row of the MCP list, always there: it turns into the form's first line when it opens.
struct OnboardingMCPAddRow: View {

    let isListEmpty: Bool
    /// True when this is the sole row in its card so all four corners match the card radius.
    var isFirst    : Bool = true
    /// The server being written, or `nil` while the row is closed.
    var draft      : MCPServerDraft?
    let onOpen     : () -> Void
    var onSave     : () -> Void = {}
    var onCancel   : () -> Void = {}

    @State
    private var isHovered = false

    private var isOpen: Bool { draft != nil }

    private var rowShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius    : isFirst ? 12 : 0,
            bottomLeadingRadius : 12,
            bottomTrailingRadius: 12,
            topTrailingRadius   : isFirst ? 12 : 0,
            style               : .continuous
        )
    }

    private var closedSubtitle: String {
        isListEmpty
            ? "Optional. Agents work without one."
            : "A command or an address."
    }

    var body: some View {
        OnboardingMCPRowHeader(
            symbol  : draft?.symbol ?? "server.rack",
            title   : isOpen ? "New server" : "Add a server",
            subtitle: draft?.kindText ?? closedSubtitle
        ) {
            EmptyView()
        } controls: {
            HStack(spacing: 6) {
                if isOpen {
                    OnboardingIconButton(
                        symbol: "checkmark",
                        help  : "Add this server",
                        action: onSave
                    )
                    .transition(.opacity)
                }
                OnboardingIconButton(
                    symbol: isOpen ? "xmark" : "plus",
                    help  : isOpen ? "Cancel" : "Add a server",
                    action: isOpen ? onCancel : onOpen
                )
            }
        }
        .background(Color.primary.opacity(isHovered && !isOpen ? 0.04 : 0), in: rowShape)
        .contentShape(rowShape)
        .onTapGesture {
            if !isOpen {
                onOpen()
            }
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}
#endif
