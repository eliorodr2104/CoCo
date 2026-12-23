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
                    shape
                        .strokeBorder(edge, lineWidth: 1)
                        .blendMode(.plusLighter)
                        .allowsHitTesting(false)
                }
            }
    }

    private var edge: LinearGradient {
        let isDark = colorScheme == .dark
        return LinearGradient(
            stops: [
                .init(color: .white.opacity(isDark ? 0.22 : 0.7), location: 0),
                .init(color: .white.opacity(isDark ? 0.04 : 0.2), location: 0.45),
                .init(color: .white.opacity(isDark ? 0.09 : 0.35), location: 1),
            ],
            startPoint: .topLeading,
            endPoint  : .bottomTrailing
        )
    }
}
#endif
