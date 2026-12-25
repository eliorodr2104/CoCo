#if os(macOS)
import AppKit
import QuartzCore

/// Plays a step of a plan as it opens or closes: what it says is uncovered in its place, or covered, and the steps
/// under it slide along. Two pictures the render server moves, over a row that is laid out once.
final class PlanFoldView: NSView {

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// `detail` is shown down to `closed` or `opened`, which is also where the steps `below` start.
    func play(
        detail  : NSImage,
        below   : NSImage?,
        closed  : CGFloat,
        opened  : CGFloat,
        isOpening: Bool,
        then end: @escaping () -> Void
    ) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated(end) }
        defer { CATransaction.commit() }

        let timing = CAMediaTimingFunction(name: .easeInEaseOut)
        if let layer = add(detail, at: 0).layer {
            let mask = CALayer()
            mask.backgroundColor = .black
            mask.anchorPoint     = CGPoint(x: 0, y: layer.contentsAreFlipped() ? 0 : 1)
            mask.frame           = CGRect(origin: .zero, size: detail.size)
            layer.mask           = mask
            let uncover = CABasicAnimation(keyPath: "bounds.size.height")
            uncover.fromValue = isOpening ? closed : opened
            uncover.toValue   = isOpening ? opened : closed
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = isOpening ? 0 : 1
            fade.toValue   = isOpening ? 1 : 0
            let group = CAAnimationGroup()
            group.animations            = [uncover, fade]
            group.duration              = TranscriptCell.motion
            group.timingFunction        = timing
            // It holds its end until the completion takes the view away.
            group.fillMode              = .forwards
            group.isRemovedOnCompletion = false
            mask.add(group, forKey: "fold")
        }
        if let below, let layer = add(below, at: isOpening ? opened : closed).layer {
            let slide = CABasicAnimation(keyPath: "transform.translation.y")
            slide.fromValue      = isOpening ? closed - opened : opened - closed
            slide.toValue        = 0
            slide.duration       = TranscriptCell.motion
            slide.timingFunction = timing
            layer.add(slide, forKey: "slide")
        }
    }

    private func add(_ image: NSImage, at y: CGFloat) -> NSImageView {
        let view = NSImageView(frame: CGRect(origin: CGPoint(x: 0, y: y), size: image.size))
        view.image        = image
        view.imageScaling = .scaleNone
        view.wantsLayer   = true
        // Only a picture of what is there: VoiceOver reads the row itself.
        view.setAccessibilityElement(false)
        addSubview(view)
        return view
    }
}
#endif
