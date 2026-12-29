#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The glass taking in a file that was let go on it: the light closes on the point and the file sinks
/// there. It has no clock of its own: `progress` goes on the animation that brings the file's card in.
struct ComposerAbsorption: View, Animatable {

    /// One drop.
    struct Drop {

        let drag: ComposerDrag
        /// Only its type is looked up, so a slow disk is never waited for.
        let icon: NSImage

        init(
            drag  : ComposerDrag,
            source: AttachmentSource?
        ) {
            self.drag = drag
            let ext   = source.map { ($0.name as NSString).pathExtension } ?? ""
            icon      = NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
        }
    }

    /// By now nothing of it is left to see.
    static let rest = Duration.milliseconds(700)

    private static let icon: CGFloat = 40

    let shape   : ComposerBodyShape
    let drop    : Drop
    var progress: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        // A spring goes a little past its end.
        let done = min(max(progress, 0), 1)
        let left = 1 - done

        ComposerDropLight(
            shape: shape,
            x    : drop.drag.x,
            rise : drop.drag.rise,
            glow : left,
            ring : 260 * left,
            pull : sin(Double(done) * Double.pi)
        )
        // Measured from the bottom edge, which stands still while the body grows.
        .overlay(alignment: .bottomLeading) {
            Image(nsImage: drop.icon)
                .resizable()
                .frame(width: Self.icon, height: Self.icon)
                .scaleEffect(0.15 + 0.85 * left)
                .blur(radius: 6 * done)
                .opacity(left)
                .offset(x: drop.drag.x - Self.icon / 2, y: Self.icon / 2 - drop.drag.rise)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
