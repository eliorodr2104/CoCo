#if os(macOS)
import SwiftUI

/// Values that are alternatives as boxes in a row: a sign, how many chats have it, and its name.
struct SidebarFilterBoxes: View {

    static let box  = CGSize(width: 74, height: 54)
    static let gap  : CGFloat = 8
    /// With the room under the boxes for the root that joins them.
    static let height = box.height + 13

    let values : [SidebarFilterValue]
    let model  : SidebarViewModel
    let isStill: Bool
    let choose : (SidebarFilterValue) -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(values) { value in
                button(value)
            }
        }
        .frame(height: Self.height, alignment: .top)
        .background {
            SidebarBoxLight(
                boxes: values.enumerated().map { index, value in
                    SidebarBoxLight.Box(
                        id           : value,
                        frame        : CGRect(origin: CGPoint(x: Self.gap / 2 + CGFloat(index) * (Self.box.width + Self.gap), y: 0), size: Self.box),
                        color        : color(of: value),
                        isChosen     : model.filter.contains(value),
                        isHighlighted: model.highlighted == value
                    )
                },
                isStill: isStill
            )
        }
    }

    private func button(_ value: SidebarFilterValue) -> some View {
        let count    = model.count(SidebarFilter().toggling(value))
        let isChosen = model.filter.contains(value)

        return Button { choose(value) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 0) {
                    icon(of: value).frame(width: 16, height: 16)
                    Spacer(minLength: 4)
                    Text("\(count)")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(isChosen ? Color.primary : SidebarInk.quiet)
                }
                Text(value.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    // For the longest names of providers.
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 9)
            .frame(width: Self.box.width, height: Self.box.height)
            // Up to the next one, so that the pointer is never between two.
            .padding(.horizontal, Self.gap / 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(value.title)
        .onHover { model.highlight(value, isInside: $0) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value.title)
        .accessibilityValue("\(count) chats")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default) { choose(value) }
    }

    @ViewBuilder
    private func icon(of value: SidebarFilterValue) -> some View {
        switch value {
            case .status(let status):
                // The tree's own signs, so that the boxes say what they mean.
                SidebarNode(reach: status.reach, color: color(of: value))
            case .provider(let provider):
                ProviderIcon(provider: provider, size: 16, showsBadge: false)
            case .period:
                EmptyView()
        }
    }

    private func color(of value: SidebarFilterValue) -> Color {
        let color = if case .status(let status) = value { status.reach.color(in: theme) } else { Color(theme.accentColorName) }
        return SidebarInk.glass(color, in: colorScheme, on: theme)
    }
}

private extension SidebarFilter.Status {

    var reach: SidebarReach {
        switch self {
            case .working: .working
            case .waiting: .waiting
            case .unread : .unread
            case .failed : .failed
        }
    }
}
#endif
