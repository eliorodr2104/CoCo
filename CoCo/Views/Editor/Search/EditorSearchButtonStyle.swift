#if os(macOS)
import SwiftUI

/// The small buttons and switches of the search: neutral, with a capsule under the pointer, and in the accent only while on.
struct EditorSearchButtonStyle: ButtonStyle {

    var isOn       = false
    /// With a hairline around it, for a button that is a word.
    var isBordered = false

    @Environment(\.isEnabled)
    private var isEnabled

    @State
    private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isLit = isEnabled && (isHovered || configuration.isPressed)
        let shade = (isBordered ? 0.06 : 0) + (isLit ? configuration.isPressed ? 0.14 : 0.08 : 0)

        configuration.label
            .font(.system(size: 11, weight: isBordered ? .medium : .semibold))
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(isBordered || isLit ? .primary : .secondary))
            .padding(.horizontal, isBordered ? 10 : 0)
            .frame(minWidth: 24, minHeight: 22)
            .background(Color.primary.opacity(shade), in: Capsule())
            .background(.tint.opacity(isOn ? 0.16 : 0), in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Color.primary.opacity(isBordered ? 0.2 : 0))
                    .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isLit)
            .animation(.easeOut(duration: 0.12), value: isOn)
            .animation(.easeOut(duration: 0.12), value: isEnabled)
    }
}
#endif
