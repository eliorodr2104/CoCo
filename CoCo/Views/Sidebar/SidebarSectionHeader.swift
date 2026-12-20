import SwiftUI

/// A project over its threads. The whole line folds them; a new chat in the project is offered
/// while the pointer is on it.
struct SidebarSectionHeader: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.control)

    let title      : String
    let threadCount: Int
    let isExpanded : Bool
    var onNewChat  : (() -> Void)?
    let action     : () -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @State
    private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: SidebarMetrics.railGap) {
                Image(systemName: "folder")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: SidebarMetrics.rail)

                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if !isExpanded, threadCount > 0 {
                    Text("\(threadCount)")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .transition(.opacity)
                }

                Spacer(minLength: onNewChat == nil ? 0 : SidebarMetrics.rail + 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .animation(
                        reducesMotion ? nil : .easeInOut(duration: 0.2),
                        value: isExpanded
                    )
                    .frame(width: SidebarMetrics.rail)
            }
            .padding(.horizontal, SidebarMetrics.rowPadding)
            .frame(height: 28)
            .contentShape(Self.shape)
            .contentShape(.focusEffect, Self.shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityAddTraits([.isButton, .isHeader])
        .accessibilityAction(.default, action)
        .overlay(alignment: .trailing) {
            if let onNewChat {
                Button("New Chat in \(title)", systemImage: "plus", action: onNewChat)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: SidebarMetrics.rail + 4, height: 28)
                    .contentShape(Rectangle())
                    .help("New chat in \(title)")
                    .opacity(isHovered ? 1 : 0)
                    .padding(.trailing, SidebarMetrics.rowPadding + SidebarMetrics.rail + 4)
            }
        }
        .onHover { isHovered = $0 }
    }
}
