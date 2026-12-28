#if os(macOS)
import SwiftUI

/// The tabs of `Details` and the glass with their two buttons, following the column at each step of its way. Only this
/// is laid out again with it, and not the toolbar's content.
struct InspectorToolbarRow: View {

    /// Of the tabs, from the column's edge.
    static let space = "details"

    let strip: InspectorTabStrip
    let add  : InspectorAddMenu

    /// Of the column, all of it.
    let width: () -> CGFloat

    /// How much of it is in the window.
    let shownWidth: () -> CGFloat

    @Binding
    var isPresented: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let pose = InspectorToolbarPose(column: shownWidth())

        HStack(spacing: InspectorToolbarPose.gap) {
            // There without a tab too: the chat's buttons end before the column.
            ZStack(alignment: .leading) {
                if isPresented {
                    // As wide as it will be from the start: on the way it is only uncovered.
                    strip
                        .padding(.leading, InspectorToolbarPose.inset)
                        .frame(width: InspectorToolbarPose(column: max(width(), ChatInspector.minimumWidth)).strip)
                        .coordinateSpace(.named(Self.space))
                        .opacity(reducesMotion ? 1 : pose.reveal)
                        .transition(.opacity)
                }
            }
            .frame(width: pose.strip, alignment: .leading)
            .clipped()

            buttons(pose)
        }
        .frame(width: pose.width, height: InspectorToolbarPose.side, alignment: .trailing)
        .padding(.horizontal, InspectorToolbarPose.inset)
        .animation(.easeOut(duration: 0.12), value: isPresented)
    }

    private func buttons(_ pose: InspectorToolbarPose) -> some View {
        HStack(spacing: 0) {
            add
                .buttonStyle(ToolbarGlassButtonStyle())
                .frame(width: InspectorToolbarPose.pillWidth - InspectorToolbarPose.side)
                .scaleEffect(reducesMotion ? 1 : 0.4 + 0.6 * pose.reveal, anchor: .trailing)
                .opacity(pose.reveal)
                .allowsHitTesting(isPresented)
                .accessibilityHidden(!isPresented)
            DetailsButton(isPresented: $isPresented)
                .buttonStyle(ToolbarGlassButtonStyle())
        }
        .frame(width: pose.pill, height: InspectorToolbarPose.side, alignment: .trailing)
        .clipShape(Capsule())
        .liquidGlassSurface(in: Capsule(), isInteractive: true)
    }
}
#endif
