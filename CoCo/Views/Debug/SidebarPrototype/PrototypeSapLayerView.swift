#if DEBUG && os(macOS)
import AppKit
import QuartzCore

/// Draws the light of the tree with Core Animation, which moves it without the app: a breath goes on at no cost to
/// it, and stops for good when the window is not in front.
final class PrototypeSapLayerView: NSView {

    struct Breath: Equatable {

        let id     : UUID
        let center : CGPoint
        let isFaint: Bool
    }

    /// Down the trunk from `from` to `turn`, and along the root to `to`.
    struct Track: Equatable {

        let from : CGPoint
        let turn : CGPoint
        let bend1: CGPoint
        let bend2: CGPoint
        let to   : CGPoint
    }

    struct Ray: Equatable {

        let id    : UUID
        let folder: CGPoint
        /// Nil for a closed project: the light is on its folder alone.
        let track : Track?
        let way   : PrototypeLight.Way
        let isWarm: Bool
    }

    private static let breathKey = "coco.prototype.breath"
    private static let haloSide : CGFloat = 20
    /// The streaks behind the light, the longest first.
    private static let tails: [(length: Double, width: CGFloat, opacity: Float)] = [(80, 1.5, 0.5), (44, 1.5, 0.9), (14, 2, 1)]
    private static let pace = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.5, 1)

    var accent   : NSColor = .controlAccentColor
    var onArrival: (UUID) -> Void = { _ in }

    private var halos: [UUID: CAGradientLayer] = [:]
    /// Rays that were set off, so that each goes once.
    private var known: Set<UUID> = []

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer           = true
        layer?.masksToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Layers that are lit now, for the tests.
    var litLayers: Int { layer?.sublayers?.count ?? 0 }
    var breathing: Int { halos.values.count { $0.animation(forKey: Self.breathKey) != nil } }

    // MARK: Breath

    func show(breaths: [Breath], isAlive: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let ids = Set(breaths.map(\.id))
        for (id, halo) in halos where !ids.contains(id) {
            halo.removeFromSuperlayer()
            halos[id] = nil
        }
        for breath in breaths {
            let halo = halos[breath.id] ?? {
                let halo = makeGlow(side: Self.haloSide)
                layer?.addSublayer(halo)
                halos[breath.id] = halo
                return halo
            }()
            // Colour weighs more on a light ground than light does on a dark one.
            halo.colors   = Self.fade(resolved(accent), isDark ? 0.75 : 0.42)
            halo.position = breath.center
            halo.opacity  = breath.isFaint ? 0.12 : 0.55
            breathe(halo, isAlive: isAlive && !breath.isFaint, phase: phase(of: breath.id))
        }
    }

    private func breathe(_ halo: CALayer, isAlive: Bool, phase: Double) {
        guard isAlive else {
            halo.removeAnimation(forKey: Self.breathKey)
            return
        }
        guard halo.animation(forKey: Self.breathKey) == nil else { return }

        let light = CABasicAnimation(keyPath: "opacity")
        light.fromValue = 0.25
        light.toValue   = 0.95
        let size = CABasicAnimation(keyPath: "transform.scale")
        size.fromValue = 0.72
        size.toValue   = 1.12

        let breath = CAAnimationGroup()
        breath.animations     = [light, size]
        breath.duration       = 1.5
        breath.autoreverses   = true
        breath.repeatCount    = .infinity
        breath.timeOffset     = phase * 3
        breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        // The screen need not be drawn at full speed for something this slow.
        breath.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 24)
        halo.add(breath, forKey: Self.breathKey)
    }

    /// Chats do not breathe together.
    private func phase(of id: UUID) -> Double {
        Double(id.uuid.0) / 255
    }

    // MARK: Travelling light

    func show(lights: [Ray]) {
        for ray in lights where known.insert(ray.id).inserted {
            send(ray)
        }
        known.formIntersection(lights.map(\.id))
    }

    private func send(_ ray: Ray) {
        guard let track = ray.track else {
            flare(at: ray.folder, isWarm: ray.isWarm, after: 0) { [weak self] in self?.onArrival(ray.id) }
            return
        }

        let path   = CGMutablePath()
        path.move(to: track.from)
        path.addLine(to: track.turn)
        path.addCurve(to: track.to, control1: track.bend1, control2: track.bend2)
        let length   = max(track.turn.y - track.from.y, 0) + 22
        let travel   = min(max(Double(length) / 620, 0.5), 1.1)
        // All of it goes at one pace, until the end of the tail is in.
        let longest  = min(Self.tails[0].length / Double(length), 1)
        let duration = travel * (1 + longest)
        let color    = resolved(ray.isWarm ? .systemOrange : accent)

        // A long faint tail, a shorter one in it, and the head.
        for tail in Self.tails {
            let streak         = CAShapeLayer()
            streak.path        = path
            streak.fillColor   = nil
            streak.strokeColor = color
            streak.lineWidth   = tail.width
            streak.lineCap     = .round
            streak.opacity     = 0
            let share          = min(tail.length / Double(length), 1)
            let (tailKey, headKey) = ray.way == .toChat ? ("strokeStart", "strokeEnd") : ("strokeEnd", "strokeStart")
            let head = CABasicAnimation(keyPath: headKey)
            let end  = CABasicAnimation(keyPath: tailKey)
            (head.fromValue, head.toValue) = ray.way == .toChat ? (0, 1 + longest) : (1, -longest)
            (end.fromValue, end.toValue)   = ray.way == .toChat
                ? (-share, 1 + longest - share)
                : (1 + share, share - longest)
            let glow = CABasicAnimation(keyPath: "opacity")
            glow.fromValue = tail.opacity
            glow.toValue   = tail.opacity
            let run = CAAnimationGroup()
            run.animations     = [head, end, glow]
            run.duration       = duration
            run.timingFunction = Self.pace
            layer?.addSublayer(streak)
            run.delegate = AnimationEnd { [weak streak] in streak?.removeFromSuperlayer() }
            streak.add(run, forKey: "coco.prototype.run")
        }

        let head = makeGlow(side: 18)
        head.colors  = Self.fade(color, 0.9)
        head.opacity = 0
        layer?.addSublayer(head)
        let ride = CAKeyframeAnimation(keyPath: "position")
        ride.path            = ray.way == .toChat ? path : path.reversed
        ride.calculationMode = .paced
        ride.duration        = travel
        let show = CAKeyframeAnimation(keyPath: "opacity")
        show.values   = [0, 1, 1, 0]
        show.keyTimes = [0, 0.15, 0.9, 1]
        show.duration = travel
        let run = CAAnimationGroup()
        run.animations     = [ride, show]
        run.duration       = duration
        run.timingFunction = Self.pace
        run.delegate       = AnimationEnd { [weak head] in head?.removeFromSuperlayer() }
        head.add(run, forKey: "coco.prototype.run")

        flare(at: ray.way == .toChat ? track.to : ray.folder, isWarm: ray.isWarm, after: travel * 0.8) { [weak self] in
            self?.onArrival(ray.id)
        }
    }

    /// Lights up where something arrived, once.
    private func flare(
        at point: CGPoint,
        isWarm  : Bool,
        after   : Double,
        then end: @escaping () -> Void
    ) {
        let glow = makeGlow(side: 30)
        glow.colors   = Self.fade(resolved(isWarm ? .systemOrange : accent), 0.85)
        glow.position = point
        glow.opacity  = 0
        layer?.addSublayer(glow)

        let light = CAKeyframeAnimation(keyPath: "opacity")
        light.values   = [0, 1, 0]
        light.keyTimes = [0, 0.25, 1]
        let size = CABasicAnimation(keyPath: "transform.scale")
        size.fromValue = 0.4
        size.toValue   = 1.25
        let burst = CAAnimationGroup()
        burst.animations     = [light, size]
        burst.duration       = 0.6
        burst.beginTime      = CACurrentMediaTime() + after
        burst.timingFunction = CAMediaTimingFunction(name: .easeOut)
        burst.delegate       = AnimationEnd { [weak glow] in
            glow?.removeFromSuperlayer()
            end()
        }
        glow.add(burst, forKey: "coco.prototype.flare")
    }

    // MARK: Parts

    private func makeGlow(side: CGFloat) -> CAGradientLayer {
        let glow = CAGradientLayer()
        glow.type       = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint   = CGPoint(x: 1, y: 1)
        glow.bounds     = CGRect(x: 0, y: 0, width: side, height: side)
        return glow
    }

    private static func fade(_ color: CGColor, _ strength: CGFloat) -> [CGColor] {
        [strength, strength * 0.35, 0].compactMap { color.copy(alpha: $0) }
    }

    private var isDark: Bool {
        effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    private func resolved(_ color: NSColor) -> CGColor {
        var result = color.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            result = (color.usingColorSpace(.sRGB) ?? color).cgColor
        }
        return result
    }

    private final class AnimationEnd: NSObject, CAAnimationDelegate {

        private let action: @MainActor () -> Void

        init(_ action: @escaping @MainActor () -> Void) {
            self.action = action
        }

        func animationDidStop(_ animation: CAAnimation, finished: Bool) {
            action()
        }
    }
}

private extension CGPath {

    /// The same curve from its end, for a path of one line and one curve.
    var reversed: CGPath {
        var points: [CGPoint] = []
        applyWithBlock { element in
            let count = switch element.pointee.type {
                case .addCurveToPoint: 3
                case .addQuadCurveToPoint: 2
                case .closeSubpath: 0
                default: 1
            }
            for index in 0 ..< count { points.append(element.pointee.points[index]) }
        }
        guard points.count == 5 else { return self }

        let path = CGMutablePath()
        path.move(to: points[4])
        path.addCurve(to: points[1], control1: points[3], control2: points[2])
        path.addLine(to: points[0])
        return path
    }
}
#endif
