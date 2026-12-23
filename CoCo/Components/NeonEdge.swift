#if os(macOS)
import SwiftUI

/// `NeonEdgeView` around a SwiftUI card: the light runs each time `trigger` changes. Goes in its background or
/// over it, and reaches past it by the bloom's room.
struct NeonEdge: View {

    let color  : Color
    let radius : CGFloat
    let trigger: Int

    var body: some View {
        Layer(color: color, radius: radius, trigger: trigger)
            .padding(-NeonEdgeView.room)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct Layer: NSViewRepresentable {

        let color  : Color
        let radius : CGFloat
        let trigger: Int

        final class Coordinator {
            var trigger = 0
        }

        func makeCoordinator() -> Coordinator {
            Coordinator()
        }

        func makeNSView(context: Context) -> NeonEdgeView {
            context.coordinator.trigger = trigger
            return NeonEdgeView()
        }

        func updateNSView(_ view: NeonEdgeView, context: Context) {
            guard trigger != context.coordinator.trigger else { return }

            context.coordinator.trigger = trigger
            view.play(head: NSColor(color), tail: NSColor(color), radius: radius)
        }
    }
}
#endif
