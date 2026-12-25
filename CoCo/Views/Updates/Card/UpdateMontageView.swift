#if os(macOS)
import AppKit
import QuartzCore

/// A horizon that fills with light as a download comes in, with a streak that runs along what is there so far. While the
/// signature is checked the streak goes over the whole of it, to and fro. Then the horizon falls flat and thickens into
/// the button that restarts the app.
///
/// Every layer is the same curve drawn wider, narrower or shorter, and Core Animation moves it: nothing is blurred, and
/// nothing is drawn by this process between two pieces of a download. The streak is capped at 60 frames, and there only
/// while the app is in front and the card in sight.
@MainActor
final class UpdateMontageView: NSView, CAAnimationDelegate {

    /// The size of the button it turns into, across the whole width.
    static let buttonHeight: CGFloat = 36
    /// From the top to the button's middle.
    static let buttonY: CGFloat = 197

    private static let lineWidth: CGFloat = 3.5
    private static let morph    : CFTimeInterval = 0.52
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
    private var accent: NSColor = .controlAccentColor
    private var spark : NSColor = .white
    private var isCalm = false
    /// Which way the streak goes next over the whole line.
    private var isReturning = false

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
        track.lineWidth  = Self.lineWidth
        halo.lineWidth   = 17
        glow.lineWidth   = 9
        line.lineWidth   = Self.lineWidth
        streak.lineWidth = Self.lineWidth - 0.5
        tip.lineWidth    = 8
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
        accent       : NSColor,
        spark        : NSColor,
        reducesMotion: Bool
    ) {
        self.accent = accent
        self.spark  = spark
        isCalm      = reducesMotion
        color()
        guard phase != self.phase else { return }

        let before = self.phase
        self.phase = phase
        // Opened again while all this is well under way: it is where it is, and does not play it all over.
        let time   = before == nil || reducesMotion ? 0 : 1.0
        switch phase {
        case .downloading(let progress):
            fill(to: progress, in: 0.28 * time)
        case .verifying:
            fill(to: 1, in: 0.3 * time)
            tip.morph("opacity", to: 0, duration: 0.3 * time)
        case .ready:
            fill(to: 1, in: 0)
            settle(in: Self.morph * time)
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

    /// The horizon goes down to the button's middle as it straightens, and only then gets thick.
    private func settle(in time: CFTimeInterval) {
        let flat = curve(isFlat: true)
        for shape in [track, halo, glow, line] {
            shape.morph("path", to: flat, duration: time, timing: .easeInEaseOut)
        }
        for shape in [track, halo, glow, tip] {
            shape.morph("opacity", to: 0, duration: time * 0.6)
        }
        line.morph("lineWidth", to: Self.buttonHeight, duration: time * 0.72, delay: time * 0.46, timing: .easeOut)
    }

    /// `strokeEnd` is a share of the length, and so is the same place on both.
    private func curve(isFlat: Bool) -> CGPath {
        let path  = CGMutablePath()
        let width = bounds.width
        if isFlat {
            let inset = Self.buttonHeight / 2
            path.move(to: CGPoint(x: inset, y: Self.buttonY))
            path.addCurve(
                to      : CGPoint(x: width - inset, y: Self.buttonY),
                control1: CGPoint(x: width * 0.33, y: Self.buttonY),
                control2: CGPoint(x: width * 0.67, y: Self.buttonY)
            )
        } else {
            path.move(to: CGPoint(x: 10, y: 112))
            path.addCurve(
                to      : CGPoint(x: width - 10, y: 112),
                control1: CGPoint(x: width * 0.24, y: -6),
                control2: CGPoint(x: width * 0.76, y: -6)
            )
        }
        return path
    }

    private func color() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            track.strokeColor  = NSColor.labelColor.withAlphaComponent(0.12).cgColor
            halo.strokeColor   = accent.withAlphaComponent(0.10).cgColor
            glow.strokeColor   = accent.withAlphaComponent(0.22).cgColor
            line.strokeColor   = accent.cgColor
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
            if isCalm || !isInSight || phase == .ready { streak.removeAnimation(forKey: "run") }
            return
        }
        let end: Double
        var isBackwards = false
        switch phase {
        case .downloading(let progress) where progress > Self.shortest:
            end = progress
        case .verifying:
            end          = 1
            isBackwards  = isReturning
            isReturning.toggle()
        default:
            return
        }

        // The head leaves first and the tail is late: it draws out, and is gone where the light ends.
        func ends(_ key: String, isHead: Bool) -> CABasicAnimation {
            let move = CABasicAnimation(keyPath: key)
            move.fromValue      = isBackwards ? end : 0
            move.toValue        = isBackwards ? 0 : end
            move.timingFunction = isHead
                ? CAMediaTimingFunction(controlPoints: 0.25, 0.4, 0.45, 1)
                : CAMediaTimingFunction(controlPoints: 0.6, 0, 0.8, 0.7)
            return move
        }
        let light = CAKeyframeAnimation(keyPath: "opacity")
        light.values   = [0, 0.95, 0.95, 0]
        light.keyTimes = [0, 0.18, 0.8, 1]

        let group = CAAnimationGroup()
        group.animations = [
            ends("strokeEnd", isHead: !isBackwards),
            ends("strokeStart", isHead: isBackwards),
            light,
        ]
        group.duration                = phase == .verifying ? 0.95 : 0.8 + 0.7 * end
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

        let isReady = phase == .ready
        for shape in [track, halo, glow, line, streak, tip] {
            shape.frame = bounds
            shape.path  = curve(isFlat: isReady && shape !== streak && shape !== tip)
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
        color()
    }
}
#endif
