#if os(macOS)
import AppKit
import QuartzCore

/// The sign of one step on a plan's rail. Each state has a shape of its own, so none is told by its colour alone: a
/// thin ring, a strong one with light around it, and a disc with a check.
final class PlanNodeLayer: CALayer {

    /// To the middle of the ring's line, which is where the rail ends.
    static let radius: CGFloat = 4.5
    private static let breathKey = "coco.plan.breath"

    private let ring  = CAShapeLayer()
    private let check = CAShapeLayer()
    /// Only the node of a step under way has one.
    private var halo  : CAGradientLayer?
    private var state : PlanStep.State?

    override init() {
        super.init()
        let radius = Self.radius
        ring.path = CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius), transform: nil)
        let tick = CGMutablePath()
        tick.addLines(between: [CGPoint(x: -2.2, y: 0.2), CGPoint(x: -0.6, y: 1.8), CGPoint(x: 2.3, y: -1.6)])
        check.path      = tick
        check.fillColor = nil
        check.lineWidth = 1.4
        check.lineCap   = .round
        check.lineJoin  = .round
        check.strokeEnd = 0
        addSublayer(ring)
        addSublayer(check)
    }

    /// Core Animation copies a layer to draw it.
    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var contentsScale: CGFloat {
        didSet { [ring, check].forEach { $0.contentsScale = contentsScale } }
    }

    var isBreathing: Bool { halo?.animation(forKey: Self.breathKey) != nil }

    /// `delay` is how long the light takes to come down the rail to it.
    func show(
        _ state : PlanStep.State,
        ink     : PlanInk,
        isLive  : Bool,
        duration: CFTimeInterval,
        delay   : CFTimeInterval
    ) {
        let isChange = self.state != nil && self.state != state && duration > 0
        self.state   = state
        let color    = ink.color(of: state)
        let fill     = switch state {
        case .pending:    ink.resolved(color, alpha: 0)
        case .inProgress: ink.resolved(color, alpha: 0.22)
        case .completed:  ink.resolved(color)
        }
        ring.morph("strokeColor", to: ink.resolved(color), duration: duration, delay: delay)
        ring.morph("fillColor", to: fill, duration: duration, delay: delay)
        ring.morph("lineWidth", to: state == .pending ? 1.25 : 1.75, duration: duration, delay: delay)
        check.strokeColor = ink.resolved(ink.ground)
        check.morph("strokeEnd", to: state == .completed ? 1.0 : 0.0, duration: duration * 0.8, delay: delay + duration * 0.3, timing: .easeOut)
        if isChange { pop(duration: duration, delay: delay) }

        let isLit = state == .inProgress && isLive
        if isLit {
            let halo = self.halo ?? makeHalo()
            // Colour weighs more on a light ground than light does on a dark one.
            let strength = ink.isDark ? 0.75 : 0.42
            halo.colors  = [strength, strength * 0.35, 0].map { ink.resolved(color, alpha: $0) }
            if halo.opacity == 0 { halo.morph("opacity", to: Float(0.6), duration: duration, delay: delay) }
        } else if let halo, halo.opacity > 0 {
            halo.removeAnimation(forKey: Self.breathKey)
            halo.morph("opacity", to: Float(0), duration: duration)
        }
    }

    /// It swells and comes back: never under its size, nor so far that the end of the rail shows inside the ring.
    private func pop(duration: CFTimeInterval, delay: CFTimeInterval) {
        let pop = CAKeyframeAnimation(keyPath: "transform.scale")
        pop.values          = [1, 1.16, 1]
        pop.keyTimes        = [0, 0.45, 1]
        pop.duration        = duration
        pop.beginTime       = convertTime(CACurrentMediaTime(), from: nil) + delay
        pop.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        add(pop, forKey: "coco.plan.pop")
    }

    /// The light of a step under way comes and goes while `isAlive`, and else stands still.
    func breathe(_ isAlive: Bool) {
        guard let halo else { return }
        guard isAlive, halo.opacity > 0 else { return halo.removeAnimation(forKey: Self.breathKey) }
        guard halo.animation(forKey: Self.breathKey) == nil else { return }

        let light = CABasicAnimation(keyPath: "opacity")
        light.fromValue = 0.3
        light.toValue   = 0.95
        let size = CABasicAnimation(keyPath: "transform.scale")
        size.fromValue = 0.75
        size.toValue   = 1.1
        let breath = CAAnimationGroup()
        breath.animations     = [light, size]
        breath.duration       = 1.5
        breath.autoreverses   = true
        breath.repeatCount    = .infinity
        breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        // It goes on for as long as the step does, and the window is put together again on each of its frames.
        breath.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 24)
        halo.add(breath, forKey: Self.breathKey)
    }

    /// A gradient and no blur, which would be worked out again on each frame.
    private func makeHalo() -> CAGradientLayer {
        let halo = CAGradientLayer()
        halo.type       = .radial
        halo.startPoint = CGPoint(x: 0.5, y: 0.5)
        halo.endPoint   = CGPoint(x: 1, y: 1)
        halo.bounds     = CGRect(x: 0, y: 0, width: 24, height: 24)
        halo.opacity    = 0
        insertSublayer(halo, at: 0)
        self.halo = halo
        return halo
    }
}
#endif
