#if os(macOS)
import SwiftUI

/// The light on a tree: the ring a row grows from, the trunk down from it, the bend, and the branch to the row, in one
/// stroke. It runs down them as it comes, and slides along the trunk to another row.
struct TreeLight: View {

    /// Longer than any window is high, and no longer.
    private static let reach: CGFloat = 3_000

    let place: TreePlace
    let color: Color
    /// Lit, and not only pointed at.
    let glows: Bool

    /// How much of it has come.
    @State
    private var run: CGFloat = 0

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let row    = place.row ?? place.fork
        let fork   = max(place.fork, row - Self.reach)
        let stroke = Stroke(length: row - fork, radius: place.radius, isWhole: place.row != nil)
            .trim(from: 0, to: run)

        stroke
            .stroke(color, style: StrokeStyle(lineWidth: TreePath.lineWidth, lineCap: .round))
            .background {
                if glows {
                    stroke
                        .stroke(color.opacity(0.7), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .blur(radius: 3)
                }
            }
            // Room for all of it: what has none is not drawn.
            .frame(width: SidebarMetrics.rail + SidebarMetrics.railGap, height: row - fork + 2 * Stroke.inset)
            .offset(y: fork - Stroke.inset)
            .animation(reducesMotion ? nil : .smooth(duration: 0.2), value: place)
            .onAppear {
                withAnimation(reducesMotion ? nil : .smooth(duration: glows ? 0.42 : 0.2)) { run = 1 }
            }
            .transition(.opacity.animation(.easeOut(duration: 0.12)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct Stroke: Shape {

        /// From the frame's top to the middle of the ring.
        static let inset: CGFloat = 8

        /// From the middle of the ring to the middle of the row.
        var length: CGFloat
        var radius: CGFloat
        let isWhole: Bool

        var animatableData: AnimatablePair<CGFloat, CGFloat> {
            get { AnimatablePair(length, radius) }
            set { (length, radius) = (newValue.first, newValue.second) }
        }

        func path(in rect: CGRect) -> Path {
            var path = Path()
            // Once around the ring from its foot, where the trunk begins.
            path.addArc(
                center    : CGPoint(x: TreePath.trunk, y: Self.inset),
                radius    : radius,
                startAngle: .degrees(90),
                endAngle  : .degrees(450),
                clockwise : false
            )
            if isWhole { path.addBranch(from: Self.inset + radius, to: Self.inset + length) }
            return path
        }
    }
}
#endif
