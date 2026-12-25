#if os(macOS)
import AppKit
import QuartzCore

/// A circle that fills with light as a download comes in, thick where it is full and thin where it is not, with a streak
/// that runs along what is there so far. While the signature is checked all of it is amber and the streak goes round and
/// round; when it is good the circle turns to the theme's accent.
///
/// Every layer is the same circle drawn wider, narrower or shorter, and Core Animation moves it: nothing is blurred, and
/// nothing is drawn by this process between two pieces of a download. The streak is capped at 60 frames, and there only
/// while the app is in front and the card in sight.
@MainActor
final class UpdateMontageView: NSView, CAAnimationDelegate {

    static let side: CGFloat = 148

    private static let trackWidth: CGFloat = 3
    private static let lineWidth : CGFloat = 10
    private static let haloWidth : CGFloat = 26
    /// Less than this is too short for a streak.
    private static let shortest = 0.06

    private let track  = CAShapeLayer()
    /// Wide and faint around the line, in place of a blur.
    private let halo   = CAShapeLayer()
    private let glow   = CAShapeLayer()
    private let line   = CAShapeLayer()
    private let streak = CAShapeLayer()
    private let tip    = CAShapeLayer()

    private var phase : UpdateMontagePhase?
    private var tint  : NSColor = .controlAccentColor
    private var spark : NSColor = .white
    private var isCalm = false

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)

        wantsLayer = true
        layer?.masksToBounds = false
        for shape in [track, halo, glow, line, streak, tip] {
            shape.fillColor = nil
            shape.lineCap   = .round
            shape.actions   = ["path": NSNull(), "strokeEnd": NSNull(), "strokeStart": NSNull(), "opacity": NSNull(), "lineWidth": NSNull(), "strokeColor": NSNull(), "bounds": NSNull(), "position": NSNull()]
            layer?.addSublayer(shape)
        }
        track.lineWidth  = Self.trackWidth
        halo.lineWidth   = Self.haloWidth
        glow.lineWidth   = 17
        line.lineWidth   = Self.lineWidth
        streak.lineWidth = Self.lineWidth - 5
        tip.lineWidth    = Self.lineWidth - 5
        for shape in [halo, glow, line, tip] { shape.strokeEnd = 0 }
        streak.opacity = 0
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
        spark        : NSColor,
        reducesMotion: Bool
    ) {
        let before = self.phase
        self.phase = phase
        self.tint  = tint
        self.spark = spark
        isCalm     = reducesMotion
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
            tip.morph("opacity", to: Float(0), duration: 0.3 * time)
        case .ready:
            color(in: isNext ? 0.7 : 0)
            fill(to: 1, in: 0)
            tip.opacity = 0
            if time > 0 { swell() }
        }
        run()
    }

    private func fill(to progress: Double, in time: CFTimeInterval) {
        for shape in [halo, glow, line] {
            shape.morph("strokeEnd", to: progress, duration: time, timing: .linear)
        }
        // A dot at the end of the line: as good as no length, and round caps.
        tip.morph("strokeEnd", to: max(progress, 0.0005), duration: time, timing: .linear)
        tip.morph("strokeStart", to: max(progress - 0.0005, 0), duration: time, timing: .linear)
    }

    /// The light around the circle opens once and comes back.
    private func swell() {
        let swell = CAKeyframeAnimation(keyPath: "lineWidth")
        swell.values          = [Self.haloWidth, Self.haloWidth + 10, Self.haloWidth]
        swell.keyTimes        = [0, 0.4, 1]
        swell.duration        = 1.1
        swell.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        halo.add(swell, forKey: "swell")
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
            guard always || line.strokeColor != tint.cgColor else { return }

            track.strokeColor = NSColor.labelColor.withAlphaComponent(0.16).cgColor
            halo.morph("strokeColor", to: tint.withAlphaComponent(0.09).cgColor, duration: time)
            glow.morph("strokeColor", to: tint.withAlphaComponent(0.20).cgColor, duration: time)
            line.morph("strokeColor", to: tint.cgColor, duration: time)
            streak.strokeColor = spark.cgColor
            tip.strokeColor    = spark.cgColor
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

        for shape in [track, halo, glow, line, streak, tip] {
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
        for shape in [track, halo, glow, line, streak, tip] { shape.contentsScale = scale }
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
