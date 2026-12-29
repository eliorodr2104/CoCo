#if os(macOS)
import SwiftUI

/// From one part to another beside it: the one goes off to a side as the other comes from the opposite one, both out
/// of focus on the way. Under Reduce Motion they only fade.
struct SectionTransition: Transition {

    /// Which way they go. What leaves was drawn before that was known, so it is asked for as it moves.
    final class Course {
        var isForward = true
    }

    static let spring    = Spring(duration: 0.32, bounce: 0)
    static let animation = Animation.spring(spring)
    static let reduced   = Animation.easeOut(duration: 0.12)

    private static let reach: CGFloat = 26

    let course       : Course
    let reducesMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .opacity(phase.isIdentity ? 1 : 0)
            .blur(radius: phase.isIdentity || reducesMotion ? 0 : 5)
            // Only drawn there: a list that goes to its place as it comes would take the way for a part of its own.
            .modifier(Shift(x: reducesMotion ? 0 : -phase.value * (course.isForward ? 1 : -1) * Self.reach))
            // Its own, or what is read as it comes would have it there at once.
            .animation(reducesMotion ? Self.reduced : Self.animation, value: phase.isIdentity)
    }

    /// `transformEffect` would be there at once: a transform of its own does not animate.
    private struct Shift: GeometryEffect {

        var x: CGFloat

        var animatableData: CGFloat {
            get { x }
            set { x = newValue }
        }

        func effectValue(size: CGSize) -> ProjectionTransform {
            ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
        }
    }
}
#endif
