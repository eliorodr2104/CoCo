#if DEBUG && os(macOS)
import SwiftUI

/// How long ago, one at most: a capsule of light slides under the one that is chosen.
struct PrototypePeriodBar: View {

    static let height: CGFloat = 30

    let model  : PrototypeSidebarModel
    let isStill: Bool
    let choose : (PrototypeFilterValue) -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    private let periods = PrototypeFilter.Period.allCases

    var body: some View {
        HStack(spacing: 0) {
            ForEach(periods) { period in
                button(period)
            }
        }
        .frame(height: Self.height)
        .background {
            GeometryReader { proxy in
                let width = proxy.size.width / CGFloat(periods.count)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.055))

                    if let index = periods.firstIndex(where: { model.highlighted == .period($0) }) {
                        Capsule()
                            .fill(Color.primary.opacity(0.09))
                            .strokeBorder(Color.primary.opacity(model.filter.period == periods[index] ? 0 : 0.5), lineWidth: 1)
                            .padding(2)
                            .frame(width: width)
                            .offset(x: width * CGFloat(index))
                    }
                    if let index = periods.firstIndex(where: { model.filter.period == $0 }) {
                        light
                            .padding(2)
                            .frame(width: width)
                            .offset(x: width * CGFloat(index))
                            .transition(isStill ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                    }
                }
            }
        }
    }

    private var light: some View {
        let color  = PrototypeFilterPanel.ink(Color(theme.accentColorName), in: colorScheme, on: theme)
        let isDark = colorScheme == .dark
        let isLit  = model.highlighted != nil && model.highlighted == model.filter.period.map(PrototypeFilterValue.period)

        return Capsule()
            .fill(LinearGradient(
                colors    : [color.opacity(isDark ? 0.1 : 0.05), color.opacity(isDark ? 0.38 : 0.2)],
                startPoint: .top,
                endPoint  : .bottom
            ))
            // As bright by day as the boxes that are on.
            .background(.white.opacity(isDark ? 0 : 0.65), in: .capsule)
            .overlay { Capsule().strokeBorder(color, lineWidth: isLit ? 2.5 : PrototypeBranch.lineWidth) }
            .shadow(color: color.opacity(isDark ? 0.45 : 0.18), radius: 4)
    }

    private func button(_ period: PrototypeFilter.Period) -> some View {
        let value = PrototypeFilterValue.period(period)

        return Button { choose(value) } label: {
            Text(period.title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { model.highlight(value, isInside: $0) }
        .accessibilityLabel(value.title)
        .accessibilityAddTraits(model.filter.contains(value) ? .isSelected : [])
    }
}
#endif
