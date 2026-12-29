#if os(macOS)
import SwiftUI

/// Luminous arc separating the two tiers of providers, with a faint surface falling away below.
/// It is also the light of the arrival: this same line comes down from above the window and stops
/// here. Drawn in SwiftUI shapes, so it looks the same at rest and under Reduce Motion.
struct OnboardingHorizon: View {

    let sagitta  : CGFloat
    let descent  : OnboardingDescent
    /// The line is in place and nothing ticks any more.
    let isSettled: Bool

    @Environment(\.colorScheme)
    private var colorScheme

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        TimelineView(.animation(paused: isSettled || descent.start == nil)) { context in
            line
                .modifier(
                    Travel(
                        offset: descent.offset(at: context.date),
                        landed: isSettled ? 1 : 0
                    )
                )
                // A line that never started down appears in place instead of rushing there.
                .animation(descent.start == nil ? nil : OnboardingDescent.skip, value: isSettled)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var line: some View {
        let arc = OnboardingHorizonShape(sagitta: sagitta)

        return ZStack {
            OnboardingHorizonShape(
                sagitta : sagitta,
                isClosed: true
            )
            .fill(
                LinearGradient(
                    colors    : [Color.primary.opacity(isDark ? 0.13 : 0.06), .clear],
                    startPoint: .top,
                    endPoint  : .bottom
                )
            )

            arc
                .stroke(Color("OnboardingLight").opacity(isDark ? 0.75 : 0.35), lineWidth: 5)
                .blur(radius: 9)

            arc
                .stroke(Color("OnboardingLight").opacity(isDark ? 0.95 : 0.6), lineWidth: 1.25)
        }
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.32),
                    .init(color: .black, location: 0.68),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .leading,
                endPoint  : .trailing
            )
            // The glow reaches above the arc's own frame.
            .padding(.vertical, -24)
        }
    }

    /// `landed` animates alone, to bring down a line whose arrival was skipped.
    private struct Travel: ViewModifier, Animatable {

        let offset: CGFloat
        var landed: CGFloat

        var animatableData: CGFloat {
            get { landed }
            set { landed = newValue }
        }

        func body(content: Content) -> some View {
            content.offset(y: offset * (1 - landed))
        }
    }
}
#endif
