#if os(macOS)
import AppKit
import QuartzCore

/// A wave of light that crosses one line of text already drawn under it: the letters it is on take the colour
/// and glow.
///
/// It lays its text out as the transcript does, so its letters fall on the ones below, and shows
/// them through a moving gradient. The sweep runs in CoreAnimation with no per-frame main-thread
/// work. Under Reduce Motion nothing is shown and the text below stays as it is, or all of it is lit at once when
/// the light is what says something (`staysLit`).
@MainActor
final class ShimmerTextView: NSView {

    private static let sweepKey = "coco.shimmerText.sweep"

    /// Whether the words are lit, still, when nothing may move.
    var staysLit = false

    private let maskGradient = CAGradientLayer()
    private var text  = NSAttributedString()
    private var stack: (NSTextStorage, NSLayoutManager, NSTextContainer)?

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        maskGradient.colors     = [0, 0.3, 1, 0.3, 0].map { NSColor.white.withAlphaComponent($0).cgColor }
        maskGradient.startPoint = CGPoint(x: 0, y: 0.5)
        maskGradient.endPoint   = CGPoint(x: 1, y: 0.5)
        // At rest the wave is off the text.
        maskGradient.locations  = [-1, -0.9, -0.8, -0.7, -0.6]
        layer?.mask = maskGradient
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func configure(text source: NSAttributedString, color: NSColor) {
        let colored = NSMutableAttributedString(attributedString: source)
        colored.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: colored.length))
        if colored != text || stack?.2.size.width != bounds.width {
            text  = colored
            // The view's own shadow: AppKit keeps its layer's in step with it.
            let glow = NSShadow()
            glow.shadowColor      = color
            glow.shadowBlurRadius = 5
            shadow = glow
            stack = RowPreparation.textStack(colored, width: bounds.width)
            needsDisplay = true
        }
        updateAnimation()
    }

    func stop() {
        maskGradient.removeAnimation(forKey: Self.sweepKey)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let (_, manager, container) = stack else { return }
        manager.drawGlyphs(forGlyphRange: manager.glyphRange(for: container), at: .zero)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // The glow reaches past the letters.
        maskGradient.frame = bounds.insetBy(dx: 0, dy: -10)
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateAnimation()
    }

    // A row put aside to be used again is only hidden, and would keep its wave going.
    override func viewDidHide() {
        super.viewDidHide()
        stop()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateAnimation()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    private func updateAnimation() {
        layer?.mask = staysLit && MotionPreferences.reducesMotion ? nil : maskGradient
        guard window != nil, !isHiddenOrHasHiddenAncestor, !MotionPreferences.reducesMotion else {
            stop()
            return
        }
        guard maskGradient.animation(forKey: Self.sweepKey) == nil else { return }

        let sweep            = CABasicAnimation(keyPath: "locations")
        sweep.fromValue      = [-0.55, -0.32, -0.10, 0.12, 0.35]
        sweep.toValue        = [0.65, 0.88, 1.10, 1.32, 1.55]
        sweep.duration       = 1.45
        sweep.repeatCount    = .infinity
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        // It goes on for as long as the agent works, and the whole window is put together again on each of its frames.
        sweep.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        maskGradient.add(sweep, forKey: Self.sweepKey)
    }
}
#endif
