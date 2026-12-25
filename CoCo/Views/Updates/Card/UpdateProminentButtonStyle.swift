#if os(macOS)
import SwiftUI

/// The one button of a card that goes on, on the theme's accent. The system's own leaves its words white on accents too
/// bright for it.
struct UpdateProminentButtonStyle: ButtonStyle {

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @State
    private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let colors = theme.prominent(in: colorScheme)

        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 30)
            .background(colors.fill, in: Capsule())
            .overlay {
                Capsule()
                    .fill(colors.ink.opacity(configuration.isPressed ? 0.16 : isHovered ? 0.08 : 0))
                    .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
#endif
