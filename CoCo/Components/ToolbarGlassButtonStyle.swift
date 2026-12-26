#if os(macOS)
import SwiftUI

/// A symbol as the window's toolbar draws it, for a button on a glass of the app's own.
struct ToolbarGlassButtonStyle: ButtonStyle {

    @State
    private var isHovered = false

    @Environment(\.isEnabled)
    private var isEnabled

    @Environment(\.appearsActive)
    private var isInFront

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.body)
            .imageScale(.large)
            .foregroundStyle(.primary)
            .opacity(!isEnabled ? 0.4 : isInFront ? 1 : 0.3)
            .frame(width: InspectorToolbarPose.side, height: InspectorToolbarPose.side)
            .background(.primary.opacity(configuration.isPressed ? 0.12 : isHovered && isEnabled ? 0.07 : 0), in: Circle().inset(by: 3))
            .contentShape(Circle())
            .contentShape(.focusEffect, Circle())
            .onHover { isHovered = $0 }
    }
}
#endif
