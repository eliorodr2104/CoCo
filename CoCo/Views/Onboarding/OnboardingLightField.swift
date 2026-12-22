#if os(macOS)
import SwiftUI

/// The single ambient light behind every onboarding stage. It drifts slowly at 30 fps while the
/// user is active, settles after 20 seconds, and stops whenever the window is inactive or hidden.
/// It glides to a new pose, but a resized window is filled at once.
struct OnboardingLightField: View {

    let pose     : OnboardingLightPose
    let descent  : OnboardingDescent
    /// The arrival is playing: every frame counts, and it runs even in an inactive window.
    let isArriving: Bool
    /// Changes with every interaction, restarting the drift.
    let activity : Int
    /// The window's size, and the size the pose was last measured at. A pose that changes along with
    /// either is following a resize.
    let sizes    : [CGSize]

    private struct ClockKey: Equatable {
        let activity : Int
        let isRunning: Bool
    }

    private static let idleDelay = Duration.seconds(20)

    @State
    private var start = Date.now

    @State
    private var drift = 0.0

    @State
    private var isPaused = true

    @State
    private var isWindowVisible = true

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var isRunning: Bool {
        appearsActive && isWindowVisible && !reducesMotion
    }

    var body: some View {
        TimelineView(
            .animation(
                minimumInterval: isArriving ? nil : 1 / 30,
                paused         : isPaused && !isArriving
            )
        ) { context in
            OnboardingLightRenderer(
                pose  : pose,
                drift : drift,
                time  : context.date.timeIntervalSince(start),
                offset: descent.offset(at: context.date),
                landed: isArriving ? 0 : 1
            )
        }
        // Innermost, so it wins: a resize is applied at once, and never starts a glide.
        .animation(nil, value: sizes)
        // Before the pose, so a skipped arrival brings the light down together with its line.
        .animation(descent.start == nil ? nil : OnboardingDescent.skip, value: isArriving)
        .animation(
            reducesMotion ? .linear(duration: 0.12) : .smooth(duration: 0.6),
            value: pose
        )
        .background {
            WindowVisibilityReader { isVisible in
                isWindowVisible = isVisible
            }
        }
        .task(id: ClockKey(activity: activity, isRunning: isRunning)) {
            await runClock()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Fades the drift out before pausing, so the light comes to rest instead of freezing.
    private func runClock() async {
        if isRunning {
            isPaused = false
            withAnimation(.easeInOut(duration: 1.2)) {
                drift = 1
            }
            try? await Task.sleep(for: Self.idleDelay)
            guard !Task.isCancelled else { return }
        }
        let settle = isRunning ? 2.0 : 0.4
        withAnimation(.easeOut(duration: settle)) {
            drift = 0
        }
        try? await Task.sleep(for: .seconds(settle))
        guard !Task.isCancelled else { return }
        isPaused = true
    }
}
#endif
