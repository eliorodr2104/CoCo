#if os(macOS)
import SwiftUI

/// A quiet card: a little brighter under the pointer, and held in while it is pressed.
struct InspectorCardStyle: ButtonStyle {

    private static let shape = CoCoRadii.shape(CoCoRadii.codeBox)

    @State
    private var isHovered = false

    @Environment(\.isEnabled)
    private var isEnabled

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    func makeBody(configuration: Configuration) -> some View {
        let isLit = isHovered && isEnabled

        configuration.label
            .opacity(isEnabled ? 1 : 0.4)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.14 : isLit ? 0.09 : isEnabled ? 0.05 : 0.02),
                in: Self.shape
            )
            .overlay {
                Self.shape.strokeBorder(Color.primary.opacity(isLit ? 0.22 : isEnabled ? 0.12 : 0.07), lineWidth: 1)
            }
            .contentShape([.interaction, .focusEffect], Self.shape)
            .scaleEffect(configuration.isPressed && !reducesMotion ? 0.98 : 1)
            .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: isLit)
            .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}
#endif
