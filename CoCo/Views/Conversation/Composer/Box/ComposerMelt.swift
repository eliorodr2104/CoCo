#if os(macOS)
import SwiftUI

/// A steered message sinking from its row into the composer's glass, as a dropped file does: it softens and
/// shrinks on its way down while a ring of light closes where it goes under. A quote's card, which brings
/// its own glass, has only the ring.
struct ComposerMelt: View, Animatable {

    /// Where the row was and where it goes, over the body's bottom edge.
    struct Path {

        let message: OutgoingMessage?
        let from   : CGFloat
        let to     : CGFloat
        /// From the body's leading edge; nil for over the first words of the row.
        var x      : CGFloat?
    }

    /// From the body's leading edge, over the first words of the row.
    private static let x: CGFloat = 170

    let shape   : ComposerBodyShape
    let path    : Path
    var progress: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let done = min(max(progress, 0), 1)
        let left = 1 - done
        let rise = path.from + (path.to - path.from) * done

        ComposerDropLight(
            shape: shape,
            x    : path.x ?? Self.x,
            rise : path.to,
            glow : 0,
            ring : 95 * left,
            pull : 0.6 * sin(Double(done) * Double.pi)
        )
        .overlay(alignment: .bottomLeading) {
            if let message = path.message {
                OutgoingLabel(message: message)
                    .frame(width: 2 * (Self.x - ComposerBodyShape.shoulderInset - 14))
                    .scaleEffect(x: 1 - 0.6 * done, y: 1 - 0.4 * done)
                    .blur(radius: 7 * done)
                    .opacity(1 - pow(done, 2))
                    .frame(height: 0)
                    .offset(x: ComposerBodyShape.shoulderInset + 14, y: -rise)
            }
        }
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
