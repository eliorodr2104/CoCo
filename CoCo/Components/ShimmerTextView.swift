#if os(macOS)
import AppKit
import QuartzCore

/// A wave of colour that crosses one line of text already drawn under it.
///
/// It lays its text out as the transcript does, so its letters fall on the ones below, and shows
/// them through a moving gradient. The sweep runs in CoreAnimation with no per-frame main-thread
/// work. Under Reduce Motion nothing is shown and the text below stays as it is.
@MainActor
final class ShimmerTextView: NSView {

    private static let sweepKey = "coco.shimmerText.sweep"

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
        maskGradient.frame = bounds
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateAnimation()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    private func updateAnimation() {
        guard window != nil, !isHidden, !MotionPreferences.reducesMotion else {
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
        maskGradient.add(sweep, forKey: Self.sweepKey)
    }
}
#endif
