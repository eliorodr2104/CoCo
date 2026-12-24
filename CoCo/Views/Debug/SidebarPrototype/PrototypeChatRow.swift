#if DEBUG && os(macOS)
import SwiftUI

struct PrototypeChatRow: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.control)

    let chat      : PrototypeChat
    let isSelected: Bool
    let isHovered : Bool
    let isDimmed  : Bool
    let onHover   : (Bool) -> Void
    let action    : () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.appearsActive)
    private var appearsActive

    private var fill: Double {
        isSelected ? (appearsActive ? 0.10 : 0.07) : isHovered ? 0.05 : 0
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(chat.thread.title)
                    .font(.system(size: 13, weight: isSelected || chat.thread.hasUnreadReply ? .semibold : .regular))
                    .frame(height: SidebarMetrics.rail)
                caption
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .padding(.top, 8)
            .padding(.leading, 6)
            .padding(.trailing, SidebarMetrics.rowPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                Self.shape.fill(Color.primary.opacity(fill)).padding(.vertical, 1)
            }
            .overlay {
                if isSelected {
                    Self.shape.strokeBorder(Color.primary.opacity(0.08)).padding(.vertical, 1)
                }
            }
            // The tree has the column before the words; the highlight stops right after the node.
            .padding(.leading, PrototypeBranch.column - 6 + SidebarMetrics.rowPadding)
            .frame(height: PrototypeRow.chatHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isDimmed ? 0.26 : 1)
        .animation(.easeOut(duration: 0.16), value: isDimmed)
        .onHover(perform: onHover)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chat.thread.title)
        .accessibilityValue(chat.thread.stateTitle)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
    }

    private var caption: Text {
        let time = SidebarThreadRow.timestamp(chat.thread.lastMessageAt)
        guard let state = chat.thread.status.caption else { return Text(time) }

        let color = chat.thread.status.color(in: theme).legible(in: colorScheme, on: theme)
        return Text("\(Text(state).foregroundStyle(color)) · \(time)")
    }
}
#endif
