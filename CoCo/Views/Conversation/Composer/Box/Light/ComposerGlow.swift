#if os(macOS)
import SwiftUI

/// Light spreading from one point of the composer's glass.
///
/// It is a plain gradient on purpose. What a shader draws reaches the screen a frame or two after the
/// glass, and while the body changes height that light would come off its edge. The point is counted from
/// a bottom corner, which stands still meanwhile.
struct ComposerGlow: View {

    /// Bottom leading or bottom trailing.
    let corner: Alignment
    /// Distance of the point from the corner's side and from the bottom edge.
    let x     : CGFloat
    let rise  : CGFloat
    /// Distances from the point, in order, at which the light is worked out. It is out past the last.
    let places: [CGFloat]
    /// White where the light is added to dark glass, near black where it is ink on light glass.
    let tone  : Double
    /// Red, green and blue light at a distance.
    let light : (CGFloat) -> SIMD3<Double>

    var body: some View {
        let radius = max(places.last ?? 0, 1)

        Color.clear
            .overlay(alignment: corner) {
                RadialGradient(
                    stops: places.map { place in
                        Gradient.Stop(
                            color   : place == radius ? .clear : color(of: light(place)),
                            location: place / radius
                        )
                    },
                    center     : .center,
                    startRadius: 0,
                    endRadius  : radius
                )
                .frame(width: 2 * radius, height: 2 * radius)
                .offset(
                    x: corner == .bottomTrailing ? radius - x : x - radius,
                    y: radius - rise
                )
            }
    }

    private func color(of light: SIMD3<Double>) -> Color {
        let alpha = min(light.max(), 1)
        guard alpha > 0.001 else { return .clear }

        // Added light is tinted by its channels; ink is tinted by what they leave out.
        let share = light.clamped(lowerBound: .zero, upperBound: .one) / alpha
        let mixed = tone > 0.5 ? tone * share : tone + (1 - tone) * (1 - share)
        return Color(
            red    : mixed.x,
            green  : mixed.y,
            blue   : mixed.z,
            opacity: alpha
        )
    }
}
#endif
