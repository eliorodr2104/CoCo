#if os(macOS)
import SwiftUI

/// A part of the diff's glass that comes into its place after the ones before it, out of focus and from a little
/// lower. Under Reduce Motion it fades in with all the others.
struct AssembledPart: ViewModifier {

    /// Past these they come together: nobody waits for a long list.
    private static let last = 7

    let order  : Int
    let isShown: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    func body(content: Content) -> some View {
        let isAway = !isShown && !reducesMotion

        content
            .opacity(isShown ? 1 : 0)
            .blur(radius: isAway ? 7 : 0)
            .offset(y: isAway ? 12 : 0)
            .animation(
                reducesMotion ? SectionTransition.reduced : .smooth(duration: 0.38).delay(Double(min(order, Self.last)) * 0.045),
                value: isShown
            )
    }
}
#endif
