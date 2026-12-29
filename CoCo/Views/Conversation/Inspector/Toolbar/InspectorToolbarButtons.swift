#if os(macOS)
import SwiftUI

/// The glass with the two buttons over `Details`. In a body of its own it is made again only while it changes, as they open,
/// and not at each width they are pulled to.
struct InspectorToolbarButtons: View {

    let add   : InspectorAddMenu
    /// Of the glass.
    let pill  : CGFloat
    /// How much of the `+` is out, from 0 to 1.
    let reveal: CGFloat

    @Binding
    var isPresented: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 0) {
            add
                .buttonStyle(ToolbarGlassButtonStyle())
                .frame(width: InspectorToolbarPose.pillWidth - InspectorToolbarPose.side)
                .scaleEffect(reducesMotion ? 1 : 0.4 + 0.6 * reveal, anchor: .trailing)
                .opacity(reveal)
                .allowsHitTesting(isPresented)
                .accessibilityHidden(!isPresented)
            DetailsButton(isPresented: $isPresented)
                .buttonStyle(ToolbarGlassButtonStyle())
        }
        .frame(width: pill, height: InspectorToolbarPose.side, alignment: .trailing)
        .clipShape(Capsule())
        .liquidGlassSurface(in: Capsule(), isInteractive: true)
    }
}
#endif
