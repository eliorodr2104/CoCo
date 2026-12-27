import SwiftUI

/// A button of the toolbar, without glass: the toolbar gives it its own, or lets it stay in the pill's.
struct SidebarToolbarButton: View {

    let title : String
    let symbol: String
    /// How many filters are on. Nothing is said of none.
    var count = 0
    var isOn  = false
    let action: () -> Void

    @State
    private var isHovered = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let accent = Color(theme.accentColorName)

        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .contentTransition(reducesMotion ? .identity : .symbolEffect(.replace))
                    .animation(.smooth(duration: 0.28), value: symbol)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                }
            }
            .foregroundStyle(isOn ? accent.legible(in: colorScheme, on: theme, tint: 0.16) : .primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                Capsule()
                    .fill(isOn ? accent.opacity(0.16) : Color.primary.opacity(isHovered ? 0.08 : 0))
                    .padding(3)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(count == 0 ? "" : "\(count) active")
    }
}
