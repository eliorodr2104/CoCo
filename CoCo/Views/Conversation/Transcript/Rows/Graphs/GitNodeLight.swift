#if os(macOS)
import AppKit
import QuartzCore

/// The light of the commit under the pointer: its dot grows into a small neon.
///
/// The render server plays it, so it costs no drawing. Under Reduce Motion it is just there.
final class GitNodeLight: CALayer {

    private static let radius: CGFloat = 6.5

    init(
        middle: CGPoint,
        color : NSColor,
        ground: NSColor,
        isRing: Bool,
        scale : CGFloat
    ) {
        super.init()

        position   = middle
        let radius = Self.radius
        let circle = CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius), transform: nil)
        // A wide bloom, then a tight one with the dot itself.
        for (blur, strength) in [(9, 0.9), (3, 1)] as [(CGFloat, Float)] {
            let dot = CAShapeLayer()
            dot.path          = circle
            dot.fillColor     = (isRing ? ground : color).cgColor
            dot.strokeColor   = color.cgColor
            dot.lineWidth     = isRing ? 2 : 0
            dot.shadowPath    = circle
            dot.shadowColor   = color.cgColor
            dot.shadowOffset  = .zero
            dot.shadowRadius  = blur
            dot.shadowOpacity = strength
            dot.contentsScale = scale
            addSublayer(dot)
        }
        if !isRing {
            // Hot in the middle, as a tube is.
            let core = CAShapeLayer()
            core.path          = CGPath(ellipseIn: CGRect(x: -2.5, y: -2.5, width: 5, height: 5), transform: nil)
            core.fillColor     = color.blended(withFraction: 0.75, of: .white)?.cgColor
            core.contentsScale = scale
            addSublayer(core)
        }
        if !MotionPreferences.reducesMotion { appear() }
    }

    /// Core Animation copies a layer to draw it.
    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private func appear() {
        let grow = CASpringAnimation(keyPath: "transform.scale")
        grow.fromValue = GitGraphMetrics.dot / Self.radius
        grow.toValue   = 1
        grow.stiffness = 420
        grow.damping   = 20
        grow.duration  = grow.settlingDuration
        add(grow, forKey: "grow")
    }

    /// Goes out, and away.
    func leave() {
        guard !MotionPreferences.reducesMotion else { return removeFromSuperlayer() }

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.16)
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated { self?.removeFromSuperlayer() }
        }
        opacity = 0
        CATransaction.commit()
    }
}
#endif
