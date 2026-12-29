#if os(macOS)
import AppKit
import SwiftUI

/// The light that crosses a card from left to right while an agent is at it: a soft fill behind what is said there, and the
/// card's outline with a glow around it.
struct CommentHalo: NSViewRepresentable {

    /// How much of the accent is behind the words where the light is strongest. They are still read there in every theme.
    static let strength: CGFloat = 0.14
    /// How far the glow goes past the card. It needs that much more room on each side.
    static let reach   : CGFloat = 4

    /// Of the card's corners.
    let radius: CGFloat

    func makeNSView(context: Context) -> Light {
        Light(radius: radius)
    }

    func updateNSView(
        _ light: Light,
        context: Context
    ) {
        let accent = Color(context.environment.cocoTheme.accentColorName).resolve(in: context.environment)
        light.paint(NSColor(accent))
        light.moves = true
    }

    final class Light: CommentMotionView {

        /// The outline, and what shines on both sides of it.
        private static let outline: [(width: CGFloat, opacity: Float)] = [(1.25, 0.9), (5, 0.2)]
        /// Of the card's width, how much is lit at a time.
        private static let width = 0.7
        /// Through these the light swells and fades without an edge anywhere.
        private static let steps = (0...8).map { Double($0) / 8 }

        private let radius: CGFloat
        private let band  = CAGradientLayer()
        private let fill  = CALayer()
        private let lines = Light.outline.map { width, opacity in
            let line = CAShapeLayer()
            line.fillColor = nil
            line.lineWidth = width
            line.opacity   = opacity
            return line
        }

        init(radius: CGFloat) {
            self.radius = radius
            band.startPoint = CGPoint(x: 0, y: 0.5)
            band.endPoint   = CGPoint(x: 1, y: 0.5)
            band.colors     = Self.steps.map { CGColor(gray: 1, alpha: pow(sin($0 * .pi), 2)) }
            // At rest it is off to the side.
            band.locations  = Self.steps.map { NSNumber(value: ($0 - 1) * Self.width) }

            let sweep = CABasicAnimation(keyPath: "locations")
            sweep.fromValue      = band.locations
            sweep.toValue        = Self.steps.map { 1 + $0 * Self.width }
            sweep.duration       = 2.2
            sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            super.init(band, by: sweep)

            fill.cornerRadius = radius
            fill.cornerCurve  = .continuous
            fill.opacity      = Float(CommentHalo.strength)
            layer?.mask = band
            for part in [fill] + lines { layer?.addSublayer(part) }
        }

        func paint(_ color: NSColor) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            fill.backgroundColor = color.cgColor
            for line in lines { line.strokeColor = color.cgColor }
            CATransaction.commit()
        }

        override func layout() {
            super.layout()
            let card = bounds.insetBy(dx: CommentHalo.reach, dy: CommentHalo.reach)
            // On the line the card has there itself.
            let path = CoCoRadii.path(card.insetBy(dx: 0.5, dy: 0.5), radius: radius - 0.5)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            band.frame = bounds
            fill.frame = card
            for line in lines {
                line.frame = bounds
                line.path  = path
            }
            CATransaction.commit()
        }
    }
}
#endif
