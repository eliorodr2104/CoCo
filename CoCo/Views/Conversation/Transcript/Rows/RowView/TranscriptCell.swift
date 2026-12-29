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
        curtain = nil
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

    /// How far the row is from its place, while it slides.
    var slidingShift: CGFloat? {
        guard let layer = view.layer, layer.animation(forKey: Self.slideKey) != nil,
              let shift = layer.presentation()?.value(forKeyPath: Self.shiftPath) as? NSNumber else { return nil }

        return CGFloat(shift.doubleValue)
    }

    private static let slideKey   = "slide"
    private static let shiftPath  = "transform.translation.y"
    private static let curtainKey = "curtain"

    /// Moves the row from `shift` points off its place back onto it and, for
    /// a row that grew, uncovers it downwards from `height` as the part it
    /// gained fades in, so the rows an expansion pushes never show through it.
    /// One still opening or closing goes on from as much of it as is seen.
    func slide(from shift: CGFloat, openingFrom height: CGFloat?, isInterrupted: Bool = false) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }

        let timing = Self.timing(isInterrupted: isInterrupted)
        if abs(shift) > 0.5 {
            let move = CABasicAnimation(keyPath: Self.shiftPath)
            move.fromValue      = shift
            move.toValue        = 0
            move.duration       = Self.motion
            move.timingFunction = timing
            layer.add(move, forKey: Self.slideKey)
        } else {
            layer.removeAnimation(forKey: Self.slideKey)
        }
        guard let height, height < layer.bounds.height else { return }

        // The edge that stays put is the row's top, wherever the layer's geometry puts it.
        let isFlipped = layer.contentsAreFlipped()
        let whole     = layer.bounds
        let seen      = curtain?.seen
        folded?.removeFromSuperview()
        folded = nil

        if let ground = rowView.ground {
            let mask = Self.window(on: ground, of: whole.size, isFlipped: isFlipped)
            layer.mask = mask
            draw(Curtain(layer: mask, top: 0), from: (seen?.height ?? height, 1), to: (whole.height, 1), timing: timing) { [weak layer] in
                layer?.mask = nil
            }
            return
        }
        // Down to where it was closed, the row stays whole.
        let base   = min(curtain?.top ?? height, whole.height)
        let gained = whole.height - base
        let kept   = CALayer()
        let opened = CALayer()
        kept.backgroundColor   = NSColor.black.cgColor
        opened.backgroundColor = NSColor.black.cgColor
        kept.frame         = CGRect(x: 0, y: isFlipped ? 0 : gained, width: whole.width, height: base)
        opened.anchorPoint = CGPoint(x: 0, y: isFlipped ? 0 : 1)
        opened.frame       = CGRect(x: 0, y: isFlipped ? base : 0, width: whole.width, height: gained)
        let mask = CALayer()
        mask.frame = whole
        mask.addSublayer(kept)
        mask.addSublayer(opened)
        layer.mask = mask
        draw(
            Curtain(layer: opened, top: base),
            from  : (max(0, (seen?.height ?? base) - base), seen?.opacity ?? 0),
            to    : (gained, 1),
            timing: timing
        ) { [weak layer] in
            layer?.mask = nil
        }
    }

    /// What shows part of the row as it opens or closes: a layer that begins `top` points down the row, as high as what
    /// is seen of the rest.
    private struct Curtain {

        let layer: CALayer
        let top  : CGFloat

        /// How much of the row is seen at this moment, and how strongly what opens or closes.
        var seen: (height: CGFloat, opacity: Float)? {
            layer.presentation().map { (top + $0.bounds.height, $0.opacity) }
        }
    }

    /// The one in use, until it is all open or closed.
    private var curtain: Curtain?

    private static func timing(isInterrupted: Bool) -> CAMediaTimingFunction {
        // One that was moving has no need to start again from rest.
        CAMediaTimingFunction(name: isInterrupted ? .easeOut : .easeInEaseOut)
    }

    /// Runs `curtain` in place of the one in use, and calls `finish` when it got to its end, not when another took over.
    private func draw(
        _ curtain: Curtain,
        from     : (height: CGFloat, opacity: Float),
        to       : (height: CGFloat, opacity: Float),
        timing   : CAMediaTimingFunction,
        finish   : @escaping () -> Void
    ) {
        self.curtain = curtain
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.curtain?.layer === curtain.layer else { return }

            self.curtain = nil
            finish()
        }
        let height = CABasicAnimation(keyPath: "bounds.size.height")
        height.fromValue = from.height
        height.toValue   = to.height
        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = from.opacity
        opacity.toValue   = to.opacity
        let group = CAAnimationGroup()
        // It holds its end until the completion takes it away.
        group.animations            = [height, opacity]
        group.duration              = Self.motion
        group.timingFunction        = timing
        group.fillMode              = .forwards
        group.isRemovedOnCompletion = false
        curtain.layer.add(group, forKey: Self.curtainKey)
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

    /// Shows `card`, what the row lost as it closed, under its new bottom edge, and folds it up into that edge as it
    /// fades out, in step with the rows under it sliding up. For a row on a ground of its own, which is one piece at
    /// every height, `card` is all of the row as it was open, and closes down to what the row is now.
    func close(_ card: NSImage, isInterrupted: Bool = false) {
        let ground = rowView.ground
        let top    = ground == nil ? view.bounds.height : 0
        let seen   = curtain?.seen
        // What was opening the row would hide what closes it.
        view.layer?.mask = nil
        folded?.removeFromSuperview()

        let overlay = NSImageView(frame: CGRect(origin: CGPoint(x: 0, y: top), size: card.size))
        overlay.image        = card
        overlay.imageScaling = .scaleNone
        overlay.wantsLayer   = true
        // Only a picture of what was there: VoiceOver reads the row itself.
        overlay.setAccessibilityElement(false)
        view.addSubview(overlay)
        folded = overlay
        guard let layer = overlay.layer else { return }

        let isFlipped = layer.contentsAreFlipped()
        let mask      = ground.map { Self.window(on: $0, of: card.size, isFlipped: isFlipped) } ?? CALayer()
        if ground == nil {
            mask.backgroundColor = NSColor.black.cgColor
            mask.anchorPoint     = CGPoint(x: 0, y: isFlipped ? 0 : 1)
            mask.frame           = layer.bounds
        }
        layer.mask = mask
        draw(
            Curtain(layer: mask, top: top),
            from  : (seen.map { min(max(0, $0.height - top), card.size.height) } ?? card.size.height, seen?.opacity ?? 1),
            to    : ground == nil ? (0, 0) : (view.bounds.height, 1),
            timing: Self.timing(isInterrupted: isInterrupted)
        ) { [weak self] in
            self?.folded?.removeFromSuperview()
            self?.folded = nil
        }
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
