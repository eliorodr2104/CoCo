#if os(macOS)
import SwiftUI

/// The onboarding's light, come to rest behind the composer: a still glow in dark appearances, a cold
/// shade in light ones. It is one still picture, redrawn only when its place changes.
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
            pose    : OnboardingLightPose(
                center   : CGPoint(x: box.midX, y: box.minY + 8),
                radius   : box.width * 0.52,
                horizon  : 1,
                intensity: Self.intensity(isDark: colorScheme == .dark)
            ),
            drift   : 0,
            time    : 0,
            offset  : 0,
            landed  : 1,
            strength: isCovered ? 0 : Self.strength(isFocused: isFocused, isActive: appearsActive)
        )
        .animation(.easeOut(duration: 0.2), value: isFocused)
        .animation(.easeOut(duration: 0.2), value: appearsActive)
        .animation(isCovered ? nil : .easeOut(duration: 0.4), value: isCovered)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// At its brightest, which it is drawn at.
    private static func intensity(isDark: Bool) -> Double {
        isDark ? 0.1625 : 0.1
    }

    /// How much of that is left while the field, or the window, is not the one in use.
    private static func strength(
        isFocused: Bool,
        isActive : Bool
    ) -> Double {
        (isFocused ? 1 : 0.8) * (isActive ? 1 : 0.4)
    }
}
#endif
