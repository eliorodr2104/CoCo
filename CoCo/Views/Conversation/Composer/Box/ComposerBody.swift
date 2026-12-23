#if os(macOS)
import SwiftUI

/// The composer's body: one sheet of regular Liquid Glass in the theme's surface tone, with an edge
/// lit from above and the light that runs along it.
struct ComposerBody: ViewModifier {

    let shape: ComposerBodyShape
    var rim = ComposerRim()

    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.cocoTheme)
    private var theme

    func body(content: Content) -> some View {
        content
            // Inside the glass's own view: laid over it, both would shine from behind the glass.
            .overlay {
                ComposerRimWave(shape: shape, rim: rim)
            }
            .liquidGlassSurface(
                in  : shape,
                tint: ComposerBox.glassTint(theme)
            )
            .overlay {
                // The solid surface draws a border of its own.
                if !reducesTransparency {
                    GeometryReader { proxy in
                        edge(proxy.size)
                    }
                    .blendMode(.plusLighter)
                    .allowsHitTesting(false)
                }
            }
    }

    /// The gradient seen through the outline. Stroked with it, the outline would be drawn again on the processor at
    /// every frame of a strip or a panel that rises; masked, both are only composited.
    private func edge(_ size: CGSize) -> some View {
        let above  = Self.reach
        let isDark = colorScheme == .dark

        return LinearGradient(
            stops: [
                .init(color: .white.opacity(isDark ? 0.22 : 0.7), location: 0),
                .init(color: .white.opacity(isDark ? 0.04 : 0.2), location: 0.45),
                .init(color: .white.opacity(isDark ? 0.09 : 0.35), location: 1),
            ],
            startPoint: UnitPoint(x: 0, y: above / max(above + size.height, 1)),
            endPoint  : .bottomTrailing
        )
        .frame(width: size.width, height: size.height + above)
        .mask(alignment: .bottom) {
            shape
                .strokeBorder(.black, lineWidth: 1)
                .frame(height: size.height)
        }
        .offset(y: -above)
    }

    /// A panel, or a strip on its way back, stands out of the bounds by no more than this. The gradient is the same
    /// one there.
    private static let reach: CGFloat = 640
}
#endif
