import SwiftUI

/// Starts a chat, beside the search field and made like it.
struct SidebarNewChatButton: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.control)

    let action: () -> Void

    @State
    private var isHovered: Bool = false

    var body: some View {
        Button("New Chat", systemImage: "square.and.pencil", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.primary)
            // The pencil sticks out of the square at the top right: centred by eye.
            .offset(x: 0.5, y: -1)
            .frame(width: SidebarMetrics.controlHeight, height: SidebarMetrics.controlHeight)
            .background(Color.primary.opacity(isHovered ? 0.10 : 0.05), in: Self.shape)
            .overlay {
                Self.shape.strokeBorder(Color.primary.opacity(0.10))
            }
            .contentShape(Self.shape)
            .onHover { isHovered = $0 }
            .help("New chat")
    }
}
