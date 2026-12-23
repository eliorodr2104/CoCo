#if os(macOS)
import simd

/// Everything `onboardingDepartureFragment` needs to draw one moment of the way into the app. Places
/// and lengths are in points from the window's top left corner. Matches `DepartureFrame` in the shader.
nonisolated struct OnboardingDepartureFrame: Equatable, Sendable {

    /// Width, height, pixels per point, and `1` in a dark window.
    var view      = SIMD4<Float>()
    /// Blur of the picture from `0` to `1`, size of the onboarding screen, its light, and how much of it
    /// has turned into the workspace.
    var stage     = SIMD4<Float>(0, 1, 1, 0)
    /// The line, a very flat ellipse that ends as the drop's root: middle and half axes.
    var line      = SIMD4<Float>()
    /// How far the ends of the line hang, its glow, the spark of the snap, and the light's fading.
    var lineLight = SIMD4<Float>()
    /// What ties the drop to the line: `x`, top, bottom, radius where it meets either.
    var neck      = SIMD4<Float>()
    /// Where the upper part ends, where the lower one begins, the radius in between, and how softly
    /// shapes run into one another.
    var cut       = SIMD4<Float>()
    /// The drop: middle and half axes.
    var drop      = SIMD4<Float>()
    /// The bead the neck leaves behind as it snaps: middle and radius. Last, how much shadow glass throws.
    var bead      = SIMD4<Float>()
    /// The drop once it has landed, opening into the composer: middle and half size.
    var box       = SIMD4<Float>()
    /// Corner radius, how far glass bends what is behind it, how far apart it takes the colours, and the
    /// strength of the ripple on it.
    var glass     = SIMD4<Float>()
    /// Where the drop hit, and how far the ripple has run.
    var ripple    = SIMD4<Float>()
    /// The composer: middle and half size.
    var composer  = SIMD4<Float>()
    /// How much of what is in the composer shows in the box, how blurred it is, and how far the two lights
    /// have run along the rim, from the middle of the bottom to the middle of the top.
    var content   = SIMD4<Float>()
    /// How far the wave is from the composer's edge, its strength, and the strength of the two lights.
    var wave      = SIMD4<Float>()
    /// The welcome: middle and half size. No size, no welcome.
    var text      = SIMD4<Float>()
    /// How far the welcome has formed, and how far below its place it starts.
    var forming   = SIMD4<Float>()
    /// The light's colour.
    var tone      = SIMD4<Float>(1, 1, 1, 1)
}
#endif
