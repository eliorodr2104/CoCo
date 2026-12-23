#if os(macOS)
import SwiftUI

/// Brings a line of the empty chat's welcome up out of a heavy blur whenever a new chat is opened. After
/// onboarding the welcome forms in the picture that lies over it, so here it is in place from the start.
struct EmptyChatEntrance: ViewModifier {

    /// Its place among the lines, from the top.
    let order: Int

    @Environment(\.departureMarks)
    private var departureMarks

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @State
    private var hasEntered = false

    func body(content: Content) -> some View {
        let isCovered = departureMarks?.isCovering == true
        let isInPlace = hasEntered || isCovered
        let isStill   = isInPlace || reducesMotion

        content
            .blur(radius: isStill ? 0 : 26)
            .offset(y: isStill ? 0 : 44)
            // None at all when covered: it would take along whatever else moves the text on its first layout.
            .animation(isCovered ? nil : .timingCurve(0.3, 0.3, 0.2, 1, duration: 0.95).delay(delay), value: hasEntered)
            // All there long before it is in focus: what comes up is a blur and not a fade.
            .opacity(isInPlace ? 1 : 0)
            .animation(isCovered ? nil : .easeOut(duration: reducesMotion ? 0.2 : 0.34).delay(delay), value: hasEntered)
            .onAppear {
                hasEntered = true
            }
    }

    private var delay: Double {
        reducesMotion ? 0 : Double(order) * 0.08
    }
}
#endif
