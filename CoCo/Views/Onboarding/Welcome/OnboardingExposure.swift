#if os(macOS)
import SwiftUI

/// Keeps content in shadow until the horizon's light has come down to it.
struct OnboardingExposure: ViewModifier {

    let descent  : OnboardingDescent
    /// Positions of the line, relative to its place at rest, over which the content lights up.
    let range    : ClosedRange<CGFloat>
    /// How visible the content is before the light arrives.
    let shadow   : Double
    /// The arrival is over or was skipped: everything is lit and nothing ticks any more.
    let isSettled: Bool

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: isSettled || descent.start == nil)) { context in
            content
                .modifier(
                    Lighting(
                        exposure: OnboardingDescent.exposure(
                            over  : range,
                            offset: descent.offset(at: context.date)
                        ),
                        fill    : isSettled ? 1 : 0,
                        shadow  : shadow
                    )
                )
                .animation(OnboardingDescent.skip, value: isSettled)
        }
    }

    /// `fill` animates alone, to bring up what a skipped arrival left in shadow.
    private struct Lighting: ViewModifier, Animatable {

        let exposure: Double
        var fill    : Double
        let shadow  : Double

        var animatableData: Double {
            get { fill }
            set { fill = newValue }
        }

        func body(content: Content) -> some View {
            let lit = max(exposure, fill)

            content
                .saturation(0.2 + 0.8 * lit)
                // A brief glint while the line passes.
                .brightness(0.5 * lit * (1 - lit))
                .opacity(shadow + (1 - shadow) * lit)
        }
    }
}
#endif
