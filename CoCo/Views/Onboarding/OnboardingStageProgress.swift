#if os(macOS)
import SwiftUI

/// One slim pill per onboarding stage, filled up to the current one. The pills never change size:
/// moving on fills the next one from its leading edge, and going back drains it.
struct OnboardingStageProgress: View {

    let current: OnboardingViewModel.Stage

    private static let pillWidth: CGFloat = 20

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 5) {
            ForEach(OnboardingViewModel.Stage.allCases) { stage in
                let isReached = stage.rawValue <= current.rawValue

                Capsule()
                    .fill(Color.primary.opacity(0.16))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(stage == current ? 1 : 0.45))
                            .frame(width: Self.pillWidth)
                            // Slides in behind the pill's own edge, so its round end is never squashed.
                            .offset(x: isReached ? 0 : -Self.pillWidth - 1)
                    }
                    .clipShape(Capsule())
                    .frame(width: Self.pillWidth, height: 4)
            }
        }
        .animation(
            reducesMotion ? .linear(duration: 0.12) : .smooth(duration: 0.5),
            value: current
        )
    }
}
#endif
