#if os(macOS)
import AppKit
import QuartzCore

/// A symbol that breathes while something is being worked on: it swells a little and dims, and comes back.
///
/// The render server plays it, so it costs the main thread nothing, and it stops whenever the view is hidden.
/// Under Reduce Motion it stands still.
@MainActor
final class PulsingIconView: NSImageView {

    private static let pulseKey = "coco.pulse"

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer   = true
        imageScaling = .scaleNone
        // The row it is in speaks for it.
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func configure(
        symbolName: String,
        pointSize : CGFloat,
        color     : NSColor
    ) {
        image               = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        symbolConfiguration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        contentTintColor    = color
        updateAnimation()
    }

    override func layout() {
        super.layout()
        updateAnimation()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateAnimation()
    }

    override func viewDidHide() {
        super.viewDidHide()
        updateAnimation()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateAnimation()
    }

    private func updateAnimation() {
        guard let layer else { return }
        guard window != nil, !isHiddenOrHasHiddenAncestor, !bounds.isEmpty, !MotionPreferences.reducesMotion else {
            layer.removeAnimation(forKey: Self.pulseKey)
            return
        }
        guard layer.animation(forKey: Self.pulseKey) == nil else { return }

        let swell = CABasicAnimation(keyPath: "transform")
        swell.fromValue = NSValue(caTransform3D: scaled(0.92, in: layer))
        swell.toValue   = NSValue(caTransform3D: scaled(1.12, in: layer))
        let dim = CABasicAnimation(keyPath: "opacity")
        dim.fromValue = 0.6
        dim.toValue   = 1
        let pulse = CAAnimationGroup()
        pulse.animations     = [swell, dim]
        pulse.duration       = 0.85
        pulse.autoreverses   = true
        pulse.repeatCount    = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        // It goes on for as long as the agent works, and the whole window is put together again on each of its frames.
        pulse.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        layer.add(pulse, forKey: Self.pulseKey)
    }

    /// Scaled about its middle, wherever AppKit anchors the layer.
    private func scaled(_ scale: CGFloat, in layer: CALayer) -> CATransform3D {
        let x = layer.bounds.width * (0.5 - layer.anchorPoint.x)
        let y = layer.bounds.height * (0.5 - layer.anchorPoint.y)
        return CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), scale, scale, 1), -x, -y, 0)
    }
}
#endif
