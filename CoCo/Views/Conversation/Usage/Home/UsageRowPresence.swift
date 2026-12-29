#if os(macOS)
import SwiftUI

/// Puts a row of the dashboard in its place, and lets it go and come back as the pane changes size. The row stays
/// built either way: only its place and opacity move, and no chart is laid out or drawn again.
struct UsageRowPresence: ViewModifier {

    /// Of all that changes place in the dashboard, so that it moves as one.
    static let movement: Animation = .smooth(duration: 0.36)

    let isShown: Bool
    let top    : CGFloat

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    func body(content: Content) -> some View {
        content
            .offset(y: top)
            .animation(reducesMotion ? nil : Self.movement, value: top)
            .opacity(isShown ? 1 : 0)
            .animation(fade, value: isShown)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }

    /// It comes back once the others have made way, and is gone before they close in. Without motion they are in their
    /// new place at once, so a row that goes leaves at once too.
    private var fade: Animation? {
        if reducesMotion {
            return isShown ? .easeOut(duration: 0.2) : nil
        }
        return isShown ? .easeOut(duration: 0.28).delay(0.12) : .easeOut(duration: 0.16)
    }
}
#endif
