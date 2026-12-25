#if os(macOS)
import AppKit
import QuartzCore

/// A thin tube of light that fills as a download comes in, over a hairline where it is not full yet, with a streak that
/// runs along what is there so far. While the signature is checked all of it is amber and the streak goes round and
/// round; when it is good the circle turns to the theme's accent.
///
/// Every line is the same circle drawn wider, narrower or shorter, and Core Animation moves it: nothing is blurred, and
/// nothing is drawn by this process between two pieces of a download. The streak is capped at 60 frames, and there only
/// while the app is in front and the card in sight.
@MainActor
final class UpdateMontageView: NSView, CAAnimationDelegate {

    static let side: CGFloat = 148

    private static let trackWidth: CGFloat = 1.5
    private static let lineWidth : CGFloat = 4.5
    /// Less than this is too short for a streak.
    private static let shortest = 0.06

    private let track  = CAShapeLayer()
    private let halos  = UpdateInk.glow.map { _ in CAShapeLayer() }
    /// The colours of the line, which only shows through it.
    private let ink    = CAGradientLayer()
    private let line   = CAShapeLayer()
    private let streak = CAShapeLayer()

    private var phase    : UpdateMontagePhase?
    private var tint     : NSColor = .controlAccentColor
    private var neighbour: NSColor = .controlAccentColor
    private var spark    : NSColor = .controlAccentColor
    private var isCalm   = false

    private var shapes: [CAShapeLayer] { [track] + halos + [line, streak] }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)

        wantsLayer = true
        layer?.masksToBounds = false
        for shape in shapes {
            shape.fillColor = nil
            shape.lineCap   = .round
            shape.actions   = ["path": NSNull(), "strokeEnd": NSNull(), "strokeStart": NSNull(), "opacity": NSNull(), "lineWidth": NSNull(), "strokeColor": NSNull(), "bounds": NSNull(), "position": NSNull()]
        }
        // From the top and back to it, so there is no seam where it closes.
        ink.type       = .conic
        ink.startPoint = CGPoint(x: 0.5, y: 0.5)
        ink.endPoint   = CGPoint(x: 0.5, y: 0)
        ink.actions    = ["colors": NSNull(), "bounds": NSNull(), "position": NSNull()]
        ink.mask       = line
        layer?.sublayers = [track] + halos + [ink, streak]

        track.lineWidth  = Self.trackWidth
        line.lineWidth   = Self.lineWidth
        streak.lineWidth = Self.lineWidth
        for (halo, glow) in zip(halos, UpdateInk.glow) { halo.lineWidth = Self.lineWidth + 2 * glow.spread }
        for shape in halos + [line] { shape.strokeEnd = 0 }
        line.strokeColor = .black
        streak.opacity   = 0
        setAccessibilityElement(false)
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(sightDidChange), name: name, object: nil)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: Showing

    func show(
        _ phase      : UpdateMontagePhase,
        tint         : NSColor,
        neighbour    : NSColor,
        spark        : NSColor,
        reducesMotion: Bool
    ) {
        let before = self.phase
        self.phase     = phase
        self.tint      = tint
        self.neighbour = neighbour
        self.spark     = spark
        isCalm         = reducesMotion
        // Opened again while all this is well under way: it is where it is, and does not play it all over.
        let isNext = before != nil && before != phase
        let time   = isNext && !reducesMotion ? 1.0 : 0
        guard before != phase else { return color(in: 0, always: false) }

        switch phase {
        case .downloading(let progress):
            color(in: 0)
            fill(to: progress ?? 0, in: 0.28 * time)
        case .verifying:
            color(in: isNext ? 0.35 : 0)
            fill(to: 1, in: 0.3 * time)
        case .ready:
            color(in: isNext ? 0.7 : 0)
            fill(to: 1, in: 0)
            if time > 0 { swell() }
        }
        run()
    }

    private func fill(to progress: Double, in time: CFTimeInterval) {
        for shape in halos + [line] {
            shape.morph("strokeEnd", to: progress, duration: time, timing: .linear)
        }
    }

    /// The light around the circle opens once and comes back.
    private func swell() {
        for halo in halos {
            let swell = CAKeyframeAnimation(keyPath: "lineWidth")
            swell.values          = [halo.lineWidth, halo.lineWidth * 1.3, halo.lineWidth]
            swell.keyTimes        = [0, 0.4, 1]
            swell.duration        = 1.1
            swell.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
            halo.add(swell, forKey: "swell")
        }
    }

    /// From the top, the way a clock goes.
    private var circle: CGPath {
        let path = CGMutablePath()
        path.addArc(
            center    : CGPoint(x: bounds.midX, y: bounds.midY),
            radius    : (min(bounds.width, bounds.height) - Self.lineWidth) / 2,
            startAngle: -.pi / 2,
            endAngle  : .pi * 1.5,
            clockwise : false
        )
        return path
    }

    /// Not `always` is for a view that was only told the same again, and may be on its way to the colour it has.
    private func color(in time: CFTimeInterval, always: Bool = true) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let colors = [tint, neighbour, tint].map(\.cgColor)
            guard always || ink.colors as? [CGColor] != colors else { return }

            track.strokeColor = NSColor.labelColor.withAlphaComponent(0.48).cgColor
            for (halo, glow) in zip(halos, UpdateInk.glow) {
                halo.morph("strokeColor", to: tint.withAlphaComponent(glow.strength).cgColor, duration: time)
            }
            ink.morph("colors", to: colors, duration: time)
            streak.strokeColor = spark.cgColor
        }
    }

    // MARK: The streak

    private var isInSight: Bool {
        NSApplication.shared.isActive && window?.occlusionState.contains(.visible) == true
    }

    /// Sends the streak off if there is a reason to and none under way.
    private func run() {
        guard !isCalm, isInSight, streak.animation(forKey: "run") == nil else {
            if isCalm || !isInSight { streak.removeAnimation(forKey: "run") }
            return
        }
        let end: Double
        switch phase {
        case .downloading(let progress?) where progress > Self.shortest: end = progress
        case .downloading(nil), .verifying:                              end = 1
        default:                                                         return
        }

        // The head leaves first and the tail is late: it draws out, and is gone where the light ends.
        func ends(_ key: String, isHead: Bool) -> CABasicAnimation {
            let move = CABasicAnimation(keyPath: key)
            move.fromValue      = 0
            move.toValue        = end
            move.timingFunction = isHead
                ? CAMediaTimingFunction(controlPoints: 0.25, 0.4, 0.45, 1)
                : CAMediaTimingFunction(controlPoints: 0.6, 0, 0.8, 0.7)
            return move
        }
        let light = CAKeyframeAnimation(keyPath: "opacity")
        light.values   = [0, 0.8, 0.8, 0]
        light.keyTimes = [0, 0.18, 0.8, 1]

        let group = CAAnimationGroup()
        group.animations = [
            ends("strokeEnd", isHead: true),
            ends("strokeStart", isHead: false),
            light,
        ]
        group.duration                = phase == .verifying ? 1.05 : 0.8 + 0.7 * end
        group.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        group.delegate                = self
        streak.add(group, forKey: "run")
    }

    /// Again, over as much of the line as there is by now.
    func animationDidStop(_ animation: CAAnimation, finished: Bool) {
        guard finished else { return }

        streak.removeAnimation(forKey: "run")
        run()
    }

    @objc
    private func sightDidChange() {
        run()
    }

    // MARK: Place

    override func layout() {
        super.layout()
        guard line.bounds.size != bounds.size else { return }

        ink.frame = bounds
        for shape in shapes {
            shape.frame = bounds
            shape.path  = circle
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        guard let window else {
            streak.removeAnimation(forKey: "run")
            return
        }
        let scale = window.backingScaleFactor
        for layer in [ink] + shapes { layer.contentsScale = scale }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sightDidChange),
            name    : NSWindow.didChangeOcclusionStateNotification,
            object  : window
        )
        run()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        color(in: 0)
    }
}
#endif
