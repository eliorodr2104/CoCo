#if DEBUG && os(macOS)
import SwiftUI

/// A project over its chats. Closed, it says what goes on inside.
struct PrototypeProjectHeader: View {

    let name      : String
    let count     : Int
    let isExpanded: Bool
    let summary   : [SidebarThreadStatus: Int]
    /// The way to one of its chats is lit, and starts here.
    let isLit     : Bool
    let action    : () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: "folder")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(isLit ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
                    .animation(.easeOut(duration: 0.14), value: isLit)
                    .frame(width: SidebarMetrics.rail)
                    .frame(width: PrototypeBranch.column, alignment: .leading)

                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)

                Spacer(minLength: 8)

                if !isExpanded {
                    news.transition(.opacity)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .animation(reducesMotion ? nil : .easeInOut(duration: 0.2), value: isExpanded)
                    .frame(width: SidebarMetrics.rail)
            }
            .lineLimit(1)
            .padding(.horizontal, SidebarMetrics.rowPadding)
            .frame(height: PrototypeRow.headerHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityAddTraits([.isButton, .isHeader])
        .accessibilityAction(.default, action)
    }

    private var accent: Color {
        Color(theme.accentColorName).legible(in: colorScheme, on: theme)
    }

    private var news: some View {
        HStack(spacing: 4) {
            if summary[.working] == nil, summary[.waiting] == nil {
                Text("\(count)").foregroundStyle(.tertiary)
            }
            word(.working, "working")
            if summary[.working] != nil, summary[.waiting] != nil {
                Text("·").foregroundStyle(.tertiary)
            }
            word(.waiting, "waiting")
        }
        .font(.system(size: 11).monospacedDigit())
        .padding(.trailing, 4)
    }

    @ViewBuilder
    private func word(_ status: SidebarThreadStatus, _ title: String) -> some View {
        if let count = summary[status] {
            Text("\(count) \(title)")
                .foregroundStyle(status.color(in: theme).legible(in: colorScheme, on: theme))
        }
    }
}
#endif
