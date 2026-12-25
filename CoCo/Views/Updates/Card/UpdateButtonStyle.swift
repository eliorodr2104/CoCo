#if os(macOS)
import SwiftUI

/// The buttons at the foot of a card: the one that goes on is on the theme's accent, any other is as large and quiet. The
/// system's own leaves its words white on accents too bright for it.
struct UpdateButtonStyle: ButtonStyle {

    var isQuiet = false
    /// As wide as it is offered, for two of them to be alike.
    var isWide  = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.isEnabled)
    private var isEnabled

    @State
    private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let colors = isQuiet ? (fill: Color.primary.opacity(0.09), ink: Color.primary) : theme.prominent(in: colorScheme)

        configuration.label
            .font(.system(size: 13, weight: isQuiet ? .medium : .semibold))
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: 32)
            .background(colors.fill, in: Capsule())
            .overlay {
                Capsule()
                    .fill(colors.ink.opacity(configuration.isPressed ? 0.16 : isHovered ? 0.08 : 0))
                    .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.5)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
#endif
