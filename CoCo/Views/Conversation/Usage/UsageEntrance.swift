#if os(macOS)
import SwiftUI

/// Brings a row of the dashboard up into its place, a little after the one above it: the greeting leads. The rows are only moved and
/// faded: a blur would draw every chart again at each frame.
struct UsageEntrance: ViewModifier {

    /// Its place among the rows, from the top.
    let order: Int
    /// The dashboard's own, so that rows arranged again for another size do not come in again.
    let hasEntered: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    func body(content: Content) -> some View {
        content
            .offset(y: hasEntered || reducesMotion ? 0 : 18)
            .opacity(hasEntered ? 1 : 0)
            .animation(Self.animation(order: order, isStill: reducesMotion), value: hasEntered)
    }

    static func delay(
        of order: Int,
        isStill : Bool
    ) -> Double {
        isStill ? 0 : Double(order) * 0.06
    }

    private static func animation(
        order  : Int,
        isStill: Bool
    ) -> Animation {
        let curve: Animation = isStill ? .easeOut(duration: 0.2) : .timingCurve(0.2, 0.7, 0.2, 1, duration: 0.5)
        return curve.delay(delay(of: order, isStill: isStill))
    }
}
#endif
