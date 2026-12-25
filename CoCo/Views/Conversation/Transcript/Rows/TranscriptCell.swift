#if os(macOS)
import AppKit

/// TranscriptCell is the recycled collection view item every row uses. It
/// owns one `TranscriptRowView`, and its selection is the keyboard focus the
/// row draws as an outline.
@MainActor
final class TranscriptCell: NSCollectionViewItem {

    static let identifier = NSUserInterfaceItemIdentifier("TranscriptCell")

    let rowView = TranscriptRowView()

    /// The card a closing tool line lost, folding away under the row.
    private var folded: NSImageView?

    /// How long a row takes to slide, open or fold.
    static let motion: CFTimeInterval = 0.22

    /// How long a row that just arrived takes to enter (`playEntrance`).
    nonisolated static let entranceDuration: CFTimeInterval = 0.17

    override func loadView() {
        view = rowView
    }

    override var isSelected: Bool {
        didSet { rowView.isFocusedRow = isSelected }
    }

    /// Whether the row is laid out but not drawn, as a sent message is held until its
    /// flight lands on it (`TranscriptController.holdNextSent()`).
    var isHeld = false {
        didSet { if isHeld != oldValue { view.alphaValue = isHeld ? 0 : 1 } }
    }

    // The collection view gives every item its layout's alpha; a held row stays undrawn.
    override func apply(_ layoutAttributes: NSCollectionViewLayoutAttributes) {
        super.apply(layoutAttributes)
        if isHeld { view.alphaValue = 0 }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        isHeld = false
        view.layer?.removeAllAnimations()
        view.layer?.mask = nil
        view.alphaValue = 1
        folded?.removeFromSuperview()
        folded = nil
        rowView.endBlurMorph()
        rowView.shimmerSummary?.stop()
        rowView.shimmerSummary?.isHidden = true
        rowView.endArrivals()
        rowView.endLineMorph()
        rowView.changesLink?.removeFromSuperview()
        rowView.changesLink = nil
        rowView.endHandoff()
        rowView.endPlanFold()
        rowView.endModelChange()
        rowView.planRail?.isHidden = true
        rowView.isHoveringRow = false
        rowView.pulsingIcon?.isHidden = true
        rowView.failureLight?.stop()
        rowView.liftedArea = nil
        rowView.interactionHost?.isHidden   = true
        rowView.errorChipsHost?.isHidden    = true
    }

    /// Moves the row from `shift` points off its place back onto it and, for
    /// a row that grew, uncovers it downwards from `height` as the part it
    /// gained fades in, so the rows an expansion pushes never show through it.
    func slide(from shift: CGFloat, openingFrom height: CGFloat?) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let timing = CAMediaTimingFunction(name: .easeInEaseOut)
        if abs(shift) > 0.5 {
            let move = CABasicAnimation(keyPath: "transform.translation.y")
            move.fromValue      = shift
            move.toValue        = 0
            move.duration       = Self.motion
            move.timingFunction = timing
            layer.add(move, forKey: "slide")
        }
        guard let height, height < layer.bounds.height else { return }
        // The edge that stays put is the row's top, wherever the layer's geometry puts it.
        let isFlipped = layer.contentsAreFlipped()
        if let ground = rowView.ground {
            let mask = Self.window(on: ground, of: layer.bounds.size, isFlipped: isFlipped)
            layer.mask = mask
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak layer, weak mask] in
                if let layer, layer.mask === mask { layer.mask = nil }
            }
            Self.animate(mask, from: height, to: layer.bounds.height, timing: timing)
            CATransaction.commit()
            return
        }
        let whole     = layer.bounds
        let gained    = whole.height - height
        let kept      = CALayer()
        let opened    = CALayer()
        kept.backgroundColor   = NSColor.black.cgColor
        opened.backgroundColor = NSColor.black.cgColor
        kept.frame         = CGRect(x: 0, y: isFlipped ? 0 : gained, width: whole.width, height: height)
        opened.anchorPoint = CGPoint(x: 0, y: isFlipped ? 0 : 1)
        opened.frame       = CGRect(x: 0, y: isFlipped ? height : 0, width: whole.width, height: gained)
        let mask = CALayer()
        mask.frame = whole
        mask.addSublayer(kept)
        mask.addSublayer(opened)
        layer.mask = mask
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak layer, weak mask] in
            if let layer, layer.mask === mask { layer.mask = nil }
        }
        let open = CABasicAnimation(keyPath: "bounds.size.height")
        open.fromValue = 0
        open.toValue   = gained
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue   = 1
        let group = CAAnimationGroup()
        group.animations     = [open, fade]
        group.duration       = Self.motion
        group.timingFunction = timing
        opened.add(group, forKey: "open")
        CATransaction.commit()
    }

    /// What shows a row on a ground of its own as it opens and closes: the ground's shape, from the row's top, so
    /// its corners stay round and its colour whole at every height.
    private static func window(on ground: CGRect, of size: CGSize, isFlipped: Bool) -> CALayer {
        let window = CALayer()
        window.backgroundColor = NSColor.black.cgColor
        window.cornerRadius    = CoCoRadii.control
        window.cornerCurve     = .continuous
        window.anchorPoint     = CGPoint(x: 0, y: isFlipped ? 0 : 1)
        window.frame           = CGRect(x: ground.minX, y: 0, width: ground.width, height: size.height)
        return window
    }

    private static func animate(_ window: CALayer, from: CGFloat, to: CGFloat, timing: CAMediaTimingFunction) {
        let grow = CABasicAnimation(keyPath: "bounds.size.height")
        grow.fromValue             = from
        grow.toValue               = to
        grow.duration              = motion
        grow.timingFunction        = timing
        grow.fillMode              = .forwards
        grow.isRemovedOnCompletion = false
        window.add(grow, forKey: "window")
    }

    /// Shows `whole`, the row as it was open, over the row as it is now, and closes it down to that. For a row on a
    /// ground of its own, which is one piece at every height.
    func close(_ whole: NSImage) {
        guard let ground = rowView.ground else { return fold(whole) }

        folded?.removeFromSuperview()
        let overlay = NSImageView(frame: CGRect(origin: .zero, size: whole.size))
        overlay.image        = whole
        overlay.imageScaling = .scaleNone
        overlay.wantsLayer   = true
        overlay.setAccessibilityElement(false)
        view.addSubview(overlay)
        folded = overlay
        guard let layer = overlay.layer else { return }

        let mask = Self.window(on: ground, of: whole.size, isFlipped: layer.contentsAreFlipped())
        layer.mask = mask
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak overlay] in
            overlay?.removeFromSuperview()
            if let self, self.folded === overlay { self.folded = nil }
        }
        Self.animate(mask, from: whole.size.height, to: view.bounds.height, timing: CAMediaTimingFunction(name: .easeInEaseOut))
        CATransaction.commit()
    }

    /// Shows `card`, what the row lost as it closed, under its new bottom edge, and folds
    /// it up into that edge as it fades out, in step with the rows under it sliding up.
    func fold(_ card: NSImage) {
        folded?.removeFromSuperview()
        let overlay = NSImageView(frame: CGRect(origin: CGPoint(x: 0, y: view.bounds.height), size: card.size))
        overlay.image        = card
        overlay.imageScaling = .scaleNone
        overlay.wantsLayer   = true
        // Only a picture of what was there: VoiceOver reads the row itself.
        overlay.setAccessibilityElement(false)
        view.addSubview(overlay)
        folded = overlay
        guard let layer = overlay.layer else { return }
        let mask = CALayer()
        mask.backgroundColor = NSColor.black.cgColor
        mask.anchorPoint     = CGPoint(x: 0, y: layer.contentsAreFlipped() ? 0 : 1)
        mask.frame           = layer.bounds
        layer.mask           = mask
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak overlay] in
            overlay?.removeFromSuperview()
            if let self, self.folded === overlay { self.folded = nil }
        }
        let shrink = CABasicAnimation(keyPath: "bounds.size.height")
        shrink.fromValue = layer.bounds.height
        shrink.toValue   = 0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue   = 0
        let group = CAAnimationGroup()
        // It holds its end, invisible, until the completion takes the overlay away.
        group.animations            = [shrink, fade]
        group.duration              = Self.motion
        group.timingFunction        = CAMediaTimingFunction(name: .easeInEaseOut)
        group.fillMode              = .forwards
        group.isRemovedOnCompletion = false
        mask.add(group, forKey: "fold")
        CATransaction.commit()
    }

    /// A short entrance for a row that just arrived (§11.4), or a slower one for
    /// each row of a conversation just opened in place of another. Reduce Motion
    /// keeps the fade and drops the movement. With a `delay` the row stays hidden
    /// until its entrance starts, its room already laid out.
    func playEntrance(reducesMotion: Bool, duration: CFTimeInterval = entranceDuration, delay: CFTimeInterval = 0) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        // The entrance wins over an exit still playing or held.
        layer.removeAnimation(forKey: Self.exitKey)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue   = 1
        let group = CAAnimationGroup()
        group.duration       = duration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        if reducesMotion {
            group.animations = [fade]
        } else {
            let rise = CABasicAnimation(keyPath: "transform.translation.y")
            rise.fromValue = 8
            rise.toValue   = 0
            group.animations = [fade, rise]
        }
        if delay > 0 {
            // Held at its start, hidden, until it begins.
            group.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
            group.fillMode  = .backwards
        }
        layer.add(group, forKey: "entrance")
    }

    /// The key of the fade a row plays as its conversation is left (`playExit`).
    static let exitKey = "exit"

    /// How long a row takes to fade out as its conversation is left.
    nonisolated static let exitDuration: CFTimeInterval = 0.15

    /// Fades the row out, `delay` seconds from now, as its conversation is left, and holds it hidden until
    /// its entrance or its reuse takes the fade away; a fade only, under Reduce Motion too. A row already
    /// fading out goes on, and one mid-entrance fades from where it is.
    func playExit(delay: CFTimeInterval = 0) {
        view.wantsLayer = true
        guard let layer = view.layer, layer.animation(forKey: Self.exitKey) == nil else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue             = layer.presentation()?.opacity ?? layer.opacity
        fade.toValue               = 0
        fade.duration              = Self.exitDuration
        fade.timingFunction        = CAMediaTimingFunction(name: .easeIn)
        fade.beginTime             = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
        fade.fillMode              = .both
        fade.isRemovedOnCompletion = false
        layer.add(fade, forKey: Self.exitKey)
    }
}
#endif
