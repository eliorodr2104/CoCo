#if os(macOS)
import AppKit
import SwiftUI

/// Three dots that hop one after the other, as the end of a sentence that goes on.
struct CommentDots: NSViewRepresentable {

    /// Else they stand still.
    let moves: Bool

    func makeNSView(context: Context) -> Row {
        Row()
    }

    func updateNSView(
        _ row  : Row,
        context: Context
    ) {
        let accent = Color(context.environment.cocoTheme.accentColorName).resolve(in: context.environment)
        row.paint(NSColor(accent).cgColor)
        row.moves = moves
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView    : Row,
        context   : Context
    ) -> CGSize? {
        Row.size
    }

    final class Row: CommentMotionView {

        private static let side: CGFloat = 4
        /// From one to the next.
        private static let step: CGFloat = 7
        private static let hop : CGFloat = 4

        /// With the room over them to hop into.
        static let size = CGSize(width: 2 * step + side, height: side + hop)

        private let dot = CALayer()

        init() {
            dot.frame        = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
            dot.cornerRadius = Self.side / 2

            let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
            hop.values          = [0, Self.hop, 0, 0]
            hop.keyTimes        = [0, 0.18, 0.4, 1]
            hop.timingFunctions = [.easeOut, .easeIn, .linear].map(CAMediaTimingFunction.init(name:))
            hop.duration        = 1.2
            super.init(dot, by: hop)

            // One dot, three times, each a little later than the one before it.
            let row = CAReplicatorLayer()
            row.instanceCount     = 3
            row.instanceDelay     = 0.16
            row.instanceTransform = CATransform3DMakeTranslation(Self.step, 0, 0)
            row.addSublayer(dot)
            layer?.addSublayer(row)
        }

        func paint(_ color: CGColor) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            dot.backgroundColor = color
            CATransaction.commit()
        }
    }
}
#endif
