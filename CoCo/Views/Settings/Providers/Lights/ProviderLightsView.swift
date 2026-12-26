#if os(macOS)
import AppKit
import QuartzCore

/// Lights in a row. Each is always lit; only the glow around it swells, one after the other. Core Animation plays it, as
/// in `ProviderShimmerView`: the main thread does nothing for it.
@MainActor
final class ProviderLightsView: NSView {

    private static let flowKey = "coco.providerLights.flow"

    private static let side: CGFloat = 7
    private static let gap : CGFloat = 7
    private static let dim : Float   = 0.18

    static func size(of count: Int) -> CGSize {
        CGSize(width: max(0, CGFloat(count) * (side + gap) - gap), height: side)
    }

    private(set) var glows: [CALayer] = []

    private var cores: [CALayer] = []

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        // The glow goes past the light.
        layer?.masksToBounds = false
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    /// Whether the glow is on its way. With Reduce Motion the lights are only lit.
    var isMoving: Bool { glows.contains { $0.animation(forKey: Self.flowKey) != nil } }

    func show(
        _ count: Int,
        color  : CGColor
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if cores.count != count {
            (cores + glows).forEach { $0.removeFromSuperlayer() }
            glows = (0 ..< count).map { circle(at: $0, outset: 2.5) }
            cores = (0 ..< count).map { circle(at: $0, outset: 0) }
            glows.forEach { $0.opacity = Self.dim }
        }
        (cores + glows).forEach { $0.backgroundColor = color }
        CATransaction.commit()
    }

    private func circle(
        at index: Int,
        outset  : CGFloat
    ) -> CALayer {
        let circle = CALayer()
        circle.frame = CGRect(x: CGFloat(index) * (Self.side + Self.gap), y: 0, width: Self.side, height: Self.side)
            .insetBy(dx: -outset, dy: -outset)
        circle.cornerRadius = circle.frame.width / 2
        layer?.addSublayer(circle)
        return circle
    }

    // MARK: - Flow

    /// A layer drops its animations when it leaves the window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateFlow()
    }

    override func viewDidHide() {
        super.viewDidHide()
        stop()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateFlow()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func updateFlow(reducesMotion: Bool? = nil) {
        guard window != nil, !isHiddenOrHasHiddenAncestor, !(reducesMotion ?? MotionPreferences.reducesMotion) else {
            stop()
            return
        }
        guard !isMoving else { return }

        let start = CACurrentMediaTime()
        for (index, glow) in glows.enumerated() {
            let swell = CAKeyframeAnimation(keyPath: "opacity")
            swell.values   = [Self.dim, 0.5, Self.dim, Self.dim]
            swell.keyTimes = [0, 0.2, 0.5, 1]

            let growth = CAKeyframeAnimation(keyPath: "transform.scale")
            growth.values   = [0.85, 1.15, 0.85, 0.85]
            growth.keyTimes = swell.keyTimes

            let flow = CAAnimationGroup()
            flow.animations  = [swell, growth]
            flow.duration    = 2.6
            flow.beginTime   = start + Double(index) * 0.22
            flow.fillMode    = .backwards
            flow.repeatCount = .infinity
            flow.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            glow.add(flow, forKey: Self.flowKey)
        }
    }

    private func stop() {
        glows.forEach { $0.removeAnimation(forKey: Self.flowKey) }
    }
}
#endif
