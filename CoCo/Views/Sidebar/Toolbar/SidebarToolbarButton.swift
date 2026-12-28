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

    /// What signs have in common that can turn into each other, as an eye and one that is crossed out.
    private var family: Substring { symbol.prefix { $0 != "." } }

    var body: some View {
        let accent = Color(theme.accentColorName)

        Button(action: action) {
            HStack(spacing: 4) {
                // Signs of two families change places as views. The system's own way from one to the other is drawn on the main
                // thread, which waits for the screen at each step of it, while the window goes from the chats to the files.
                ZStack {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .medium))
                        .contentTransition(reducesMotion ? .identity : .symbolEffect(.replace))
                        .id(family)
                        .transition(reducesMotion ? .identity : .scale(scale: 0.6).combined(with: .opacity))
                }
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
