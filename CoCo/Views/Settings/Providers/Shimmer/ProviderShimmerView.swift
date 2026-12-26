#if os(macOS)
import AppKit
import QuartzCore

/// The place of something still being read, with a light that crosses the whole pane and shows in each of them as it
/// goes by. Core Animation plays it, as in `ShimmerTextView`: the main thread does nothing for it.
@MainActor
final class ProviderShimmerView: NSView {

    private static let sweepKey = "coco.providerShimmer.sweep"

    private let light = CAGradientLayer()

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerCurve   = .continuous
        layer?.masksToBounds = true

        light.startPoint = CGPoint(x: 0, y: 0.5)
        light.endPoint   = CGPoint(x: 1, y: 0.5)
        // At rest it is off to the side.
        light.locations  = [-0.4, -0.2, 0]
        layer?.addSublayer(light)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    var cornerRadius: CGFloat = 0 {
        didSet { layer?.cornerRadius = cornerRadius }
    }

    /// Whether the light is on its way. With Reduce Motion there is only the place.
    var isMoving: Bool { light.animation(forKey: Self.sweepKey) != nil }

    override func layout() {
        super.layout()
        // As wide as the pane, wherever this one is in it: together they are one light.
        let pane  = enclosingScrollView ?? window?.contentView ?? self
        let place = convert(pane.bounds, from: pane)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        light.frame = CGRect(x: place.minX, y: 0, width: place.width, height: bounds.height)
        CATransaction.commit()
    }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
        light.colors           = [0, 0.12, 0].map { NSColor.labelColor.withAlphaComponent($0).cgColor }
    }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
        updateSweep()
    }

    override func viewDidHide() {
        super.viewDidHide()
        light.removeAnimation(forKey: Self.sweepKey)
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateSweep()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func updateSweep(reducesMotion: Bool? = nil) {
        let reducesMotion = reducesMotion ?? MotionPreferences.reducesMotion
        guard window != nil, !isHiddenOrHasHiddenAncestor, !reducesMotion else {
            light.removeAnimation(forKey: Self.sweepKey)
            return
        }
        guard !isMoving else { return }

        let sweep            = CABasicAnimation(keyPath: "locations")
        sweep.fromValue      = [-0.4, -0.2, 0]
        sweep.toValue        = [1, 1.2, 1.4]
        sweep.duration       = 1.2
        sweep.repeatCount    = .infinity
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sweep.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        light.add(sweep, forKey: Self.sweepKey)
    }
}
#endif
