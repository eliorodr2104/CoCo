#if os(macOS)
import SwiftUI

/// The glass under a card over the conversation, of the composer's own kind.
///
/// Over the composer the two are one piece, and what is under the card stays sharp. Glass that fades is a
/// piece by itself again and blurs the row it is on, so to go into the composer the card only loses its edge.
struct QuoteCardGlass<Outline: Shape>: ViewModifier {

    let shape    : Outline
    /// Its own outline, and its own surface under Reduce Transparency.
    let hasEdge  : Bool
    /// Fades all of it. An opacity around glass is not drawn, so each part has its own.
    let isVisible: Bool

    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.cocoTheme)
    private var theme

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .background {
                if reducesTransparency {
                    shape
                        .fill(Color(theme.surfaceColorName))
                        .opacity(hasEdge && isVisible ? 1 : 0)
                }
            }
            .glassEffect(
                reducesTransparency || !isVisible ? .identity : .regular.tint(ComposerBox.glassTint(theme)),
                in: shape
            )
            // In its place from the start, not grown out of the composer's glass beside it.
            .glassEffectTransition(.identity)
            .overlay {
                // The inner half of a line twice as wide.
                shape
                    .stroke(edge, lineWidth: 2)
                    .clipShape(shape)
                    .blendMode(reducesTransparency ? .normal : .plusLighter)
                    .opacity(hasEdge && isVisible ? 1 : 0)
                    .allowsHitTesting(false)
            }
    }

    private var edge: AnyShapeStyle {
        guard !reducesTransparency else { return AnyShapeStyle(Color.primary.opacity(0.22)) }

        return AnyShapeStyle(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.5))
    }
}
#endif
