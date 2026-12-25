#if os(macOS)
import SwiftUI

/// The commands of the agent over the composer's glass. It never takes the keyboard from the field.
struct ComposerCommandPopover: View {

    private static let width    : CGFloat = 380
    private static let rowHeight: CGFloat = 40
    private static let inset    : CGFloat = 6
    private static let rowShape = CoCoRadii.shape(
        CoCoRadii.concentric(outer: ComposerBox.cornerRadius, padding: inset)
    )

    let menu     : ComposerCommandMenu
    let maxWidth : CGFloat
    let maxHeight: CGFloat
    let choose   : (AgentCommand) -> Void

    private var highlighted: AgentCommand? {
        menu.matches.indices.contains(menu.highlighted) ? menu.matches[menu.highlighted] : nil
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(menu.matches) { command in
                        Button {
                            choose(command)
                        } label: {
                            row(command)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(command == highlighted ? .isSelected : [])
                    }
                }
                .padding(Self.inset)
            }
            .onChange(of: highlighted) {
                guard let highlighted else { return }

                proxy.scrollTo(highlighted.id)
                // The keyboard is in the field, so nothing else says where the arrows are.
                AccessibilityNotification.Announcement(highlighted.name).post()
            }
        }
        // Told, not measured: measuring would lay out every row.
        .frame(
            width : min(Self.width, max(maxWidth, 160)),
            height: min(CGFloat(menu.matches.count) * Self.rowHeight + 2 * Self.inset, 7 * Self.rowHeight, max(maxHeight, Self.rowHeight))
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Commands")
    }

    private func row(_ command: AgentCommand) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Text("/\(command.name)")
                    .font(.system(size: 12.5, weight: .medium))
                if let hint = command.hint {
                    Text(hint)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            if let detail = command.detail {
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: Self.rowHeight, maxHeight: Self.rowHeight, alignment: .leading)
        .background(.secondary.opacity(command == highlighted ? 0.22 : 0), in: Self.rowShape)
        .contentShape(Self.rowShape)
    }
}
#endif
