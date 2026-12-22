#if os(macOS)
import SwiftUI

/// Where the ambient light sits and how it is shaped. One light serves every stage: it moves
/// between poses instead of being replaced.
nonisolated struct OnboardingLightPose: Equatable, Sendable {

    var center   : CGPoint
    var radius   : CGFloat
    /// `0` is a round glow, `1` a wide glow along the welcome horizon.
    var horizon  : Double
    var intensity: Double

    static func maximumIntensity(isDark: Bool) -> Double {
        isDark ? 0.34 : 0.10
    }
}

nonisolated extension OnboardingLightPose {

    typealias AnimatableValues = AnimatablePair<
        AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat>,
        AnimatablePair<Double, Double>
    >

    var animatableValues: AnimatableValues {
        get {
            AnimatablePair(
                AnimatablePair(
                    AnimatablePair(center.x, center.y),
                    radius
                ),
                AnimatablePair(horizon, intensity)
            )
        }
        set {
            center    = CGPoint(x: newValue.first.first.first, y: newValue.first.first.second)
            radius    = newValue.first.second
            horizon   = newValue.second.first
            intensity = newValue.second.second
        }
    }
}
#endif
