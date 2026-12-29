#if os(macOS)
import SwiftUI

/// Light falling on the composer's glass around one point: a soft pool on the sheet, brighter where it
/// meets the rim, and a ring that can close on the point. It never leaves the outline.
struct ComposerDropLight: View, Animatable {

    private static let places = stride(from: CGFloat(0), through: 360, by: 9).map { $0 }

    let shape: ComposerBodyShape
    var x    : CGFloat
    /// Height of the point over the body's bottom edge.
    var rise : CGFloat
    var glow : Double
    /// Radius of the ring, and how bright it is.
    var ring : CGFloat = 0
    var pull : Double = 0

    @Environment(\.colorScheme)
    private var colorScheme

    nonisolated var animatableData: AnimatablePair<
        AnimatablePair<CGFloat, CGFloat>,
        AnimatablePair<Double, AnimatablePair<CGFloat, Double>>
    > {
        get {
            AnimatablePair(AnimatablePair(x, rise), AnimatablePair(glow, AnimatablePair(ring, pull)))
        }
        set {
            x    = newValue.first.first
            rise = newValue.first.second
            glow = newValue.second.first
            ring = newValue.second.second.first
            pull = newValue.second.second.second
        }
    }

    var body: some View {
        let isDark = colorScheme == .dark

        ZStack {
            light(spread: 150, strength: isDark ? 0.24 : 0.7, tone: 1)
            // The thickness of the glass, seen where the light grazes its edge.
            light(spread: 130, strength: isDark ? 0.42 : 0.8, tone: 1)
                .mask {
                    shape
                        .strokeBorder(.black, lineWidth: 9)
                        .blur(radius: 4)
                }
            light(spread: 120, strength: isDark ? 1 : 0.55, tone: isDark ? 1 : 0.16)
                .mask {
                    shape.strokeBorder(.black, lineWidth: 1.5)
                }
        }
        .clipShape(shape)
        .blendMode(isDark ? .plusLighter : .normal)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func light(
        spread  : CGFloat,
        strength: Double,
        tone    : Double
    ) -> ComposerGlow {
        let glow = glow * strength
        let pull = pull * strength

        return ComposerGlow(
            corner: .bottomLeading,
            x     : x,
            rise  : rise,
            places: Self.places,
            tone  : tone
        ) { distance in
            func light(_ widening: Double, _ shift: Double) -> Double {
                let pool = distance / (spread * widening)
                let band = (distance - ring - shift) / 26
                return exp(-pool * pool) * glow + exp(-band * band) * pull
            }
            return SIMD3(light(1.03, 4), light(1, 0), light(0.98, -4))
        }
    }
}
#endif
