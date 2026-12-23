#if os(macOS)
import SwiftUI

/// The onboarding's light, come to rest behind the composer: a still glow in dark appearances, a cold
/// shade in light ones. It is one still picture, redrawn only when its strength or place changes.
struct ComposerBacklight: View {

    /// How far above the composer the light can still be seen.
    static let reach: CGFloat = 300

    /// The composer's box, in this view's space.
    let box      : CGRect
    let isFocused: Bool

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.departureMarks)
    private var departureMarks

    /// The picture that leads here from the onboarding ends on the bare ground: until it is gone,
    /// the light would show around it as a patch.
    private var isCovered: Bool {
        departureMarks?.isCovering == true
    }

    var body: some View {
        OnboardingLightRenderer(
            pose  : OnboardingLightPose(
                center   : CGPoint(x: box.midX, y: box.minY + 8),
                radius   : box.width * 0.52,
                horizon  : 1,
                intensity: isCovered ? 0 : Self.intensity(
                    isDark   : colorScheme == .dark,
                    isFocused: isFocused,
                    isActive : appearsActive
                )
            ),
            drift : 0,
            time  : 0,
            offset: 0,
            landed: 1
        )
        .animation(.easeOut(duration: 0.2), value: isFocused)
        .animation(.easeOut(duration: 0.2), value: appearsActive)
        .animation(isCovered ? nil : .easeOut(duration: 0.4), value: isCovered)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    nonisolated static func intensity(
        isDark   : Bool,
        isFocused: Bool,
        isActive : Bool
    ) -> Double {
        (isDark ? 0.13 : 0.08) * (isFocused ? 1.25 : 1) * (isActive ? 1 : 0.4)
    }
}
#endif
