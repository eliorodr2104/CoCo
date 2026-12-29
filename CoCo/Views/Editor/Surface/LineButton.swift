#if os(macOS)
import AppKit

/// The + in the place of a line's number, and the number as one becomes the other.
///
/// Core Animation plays that, and nothing moves before or after.
@MainActor
final class LineButton {

    static let side: CGFloat = 17

    let layer = CALayer()

    private let number = CALayer()
    private let glass  = CALayer()
    private let plus   = CAShapeLayer()
    /// Told apart, for one that comes back on its way out not to be taken away.
    private var turn   = 0

    init() {
        let bounds = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
        glass.bounds       = bounds
        glass.cornerRadius = CoCoRadii.mini - 1
        glass.cornerCurve  = .continuous
        glass.borderWidth  = 0.5
        glass.opacity      = 0
        glass.transform    = Self.small
        plus.frame         = bounds
        plus.path          = Self.cross(in: bounds)
        plus.lineWidth     = 1.5
        plus.lineCap       = .round
        glass.addSublayer(plus)
        layer.addSublayer(number)
        layer.addSublayer(glass)
    }

    /// Whether the + is there, or on its way.
    var isShown : Bool { glass.opacity == 1 }
    var isMoving: Bool { [number, glass].contains { $0.animationKeys()?.isEmpty == false } }

    func paint(_ colors: (fill: NSColor, edge: NSColor, ink: NSColor)) {
        still {
            glass.backgroundColor = colors.fill.cgColor
            glass.borderColor     = colors.edge.cgColor
            plus.strokeColor      = colors.ink.cgColor
        }
    }

    /// Puts both where the line is by now.
    func place(_ button: CGRect, number frame: CGRect) {
        still {
            glass.position  = CGPoint(x: button.midX, y: button.midY)
            number.bounds   = CGRect(origin: .zero, size: frame.size)
            number.position = CGPoint(x: frame.midX, y: frame.midY)
        }
    }

    /// What the number looks like now, or nothing where a line has none.
    func write(_ picture: CGImage?) {
        still { number.contents = picture }
    }

    func show(over duration: TimeInterval) {
        turn += 1
        still { morph(isShown: true, over: duration) }
    }

    /// Has the number back, and then says so.
    func hide(over duration: TimeInterval, then finish: @escaping () -> Void) {
        turn += 1
        guard duration > 0 else {
            still { morph(isShown: false, over: 0) }
            return finish()
        }

        let own = turn
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated {
                if self?.turn == own { finish() }
            }
        }
        still { morph(isShown: false, over: duration) }
        CATransaction.commit()
    }

    private func morph(isShown: Bool, over duration: TimeInterval) {
        for (part, isThere) in [(glass, isShown), (number, !isShown)] {
            let now = part.presentation() ?? part
            let old = (opacity: now.opacity, transform: now.transform)
            part.opacity   = isThere ? 1 : 0
            part.transform = isThere ? CATransform3DIdentity : Self.small
            part.removeAllAnimations()
            guard duration > 0 else { continue }

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = old.opacity
            let grow = CABasicAnimation(keyPath: "transform")
            grow.fromValue = NSValue(caTransform3D: old.transform)
            let both = CAAnimationGroup()
            both.animations     = [fade, grow]
            both.duration       = duration
            both.timingFunction = CAMediaTimingFunction(name: .easeOut)
            part.add(both, forKey: "morph")
        }
    }

    /// Without the animations a layer has of its own.
    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private static let small = CATransform3DMakeScale(0.6, 0.6, 1)

    private static func cross(in bounds: CGRect) -> CGPath {
        let path = CGMutablePath()
        let arm: CGFloat = 3.75
        path.move(to: CGPoint(x: bounds.midX - arm, y: bounds.midY))
        path.addLine(to: CGPoint(x: bounds.midX + arm, y: bounds.midY))
        path.move(to: CGPoint(x: bounds.midX, y: bounds.midY - arm))
        path.addLine(to: CGPoint(x: bounds.midX, y: bounds.midY + arm))
        return path
    }
}
#endif
