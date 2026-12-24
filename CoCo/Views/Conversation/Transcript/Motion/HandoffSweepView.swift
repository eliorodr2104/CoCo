#if os(macOS)
import AppKit
import QuartzCore

/// The one pass of light that turns one agent's name into another's: where it has been the old one is gone and the
/// new one is there, its letters still lit, and at the end it leaves along the hairlines on both sides.
///
/// It is all CoreAnimation, plays once, and holds nothing when it is done.
@MainActor
final class HandoffSweepView: NSView {

    static let duration: CFTimeInterval = 0.9
    /// The room around the words for their glow.
    static let outset: CGFloat = 8

    /// How soft the edge of the light is, and how long the letters behind it stay lit, of the way across.
    private static let edge : CGFloat = 0.06
    private static let trail: CGFloat = 0.34
    /// When the light starts across, is across, and is out of the hairlines, of the whole.
    private static let start  : Double = 0.10
    private static let across : Double = 0.66
    private static let leaving: Double = 0.50

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func play(
        old       : NSImage,
        new       : NSImage,
        lit       : NSImage,
        in span   : ClosedRange<CGFloat>,
        along rules: [ClosedRange<CGFloat>],
        color     : NSColor,
        completion: @escaping @MainActor () -> Void
    ) {
        guard let layer, let scale = window?.backingScaleFactor else { return completion() }

        let area = CGRect(x: span.lowerBound, y: 0, width: span.upperBound - span.lowerBound, height: bounds.height)
        let edge = Self.edge
        // Where the light is at each end of its way, wholly off the words.
        let from = -edge
        let to   = 1 + Self.trail

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated { completion() }
        }

        layer.addSublayer(piece(old, in: area, scale: scale, alphas: [0, 1], at: { [$0, $0 + edge] }, from: from, to: to))
        layer.addSublayer(piece(new, in: area, scale: scale, alphas: [1, 0], at: { [$0, $0 + edge] }, from: from, to: to))
        let light = piece(
            lit,
            in    : area,
            scale : scale,
            alphas: [0, 1, 0],
            at    : { [$0 - Self.trail, $0, $0 + edge] },
            from  : from,
            to    : to
        )
        effectiveAppearance.performAsCurrentDrawingAppearance {
            light.shadowColor = color.cgColor
        }
        light.shadowOpacity = 0.9
        light.shadowRadius  = 4
        light.shadowOffset  = .zero
        layer.addSublayer(light)

        for (index, rule) in rules.enumerated() where rule.upperBound - rule.lowerBound > 8 {
            layer.addSublayer(wave(along: rule, isLeading: index == 0, color: color))
        }
        CATransaction.commit()
    }

    /// A picture seen through a gradient that crosses it.
    private func piece(
        _ image: NSImage,
        in area: CGRect,
        scale  : CGFloat,
        alphas : [CGFloat],
        at stops: (CGFloat) -> [CGFloat],
        from   : CGFloat,
        to     : CGFloat
    ) -> CALayer {
        let holder = CALayer()
        holder.frame         = area
        holder.contents      = image.layerContents(forContentsScale: scale)
        holder.contentsScale = scale

        let mask = CAGradientLayer()
        mask.frame      = holder.bounds
        mask.startPoint = CGPoint(x: 0, y: 0.5)
        mask.endPoint   = CGPoint(x: 1, y: 0.5)
        mask.colors     = alphas.map { CGColor(gray: 1, alpha: $0) }
        mask.locations  = stops(to).map { $0 as NSNumber }
        holder.mask     = mask

        let move = CAKeyframeAnimation(keyPath: "locations")
        move.values          = [stops(from), stops(from), stops(to), stops(to)]
        move.keyTimes        = [0, Self.start as NSNumber, Self.across as NSNumber, 1]
        move.timingFunctions = [.linear, .easeInEaseOut, .linear].map(CAMediaTimingFunction.init(name:))
        move.duration        = Self.duration
        mask.add(move, forKey: "sweep")
        return holder
    }

    /// The light going out along a hairline, away from the words.
    private func wave(
        along rule: ClosedRange<CGFloat>,
        isLeading : Bool,
        color     : NSColor
    ) -> CALayer {
        let track = CALayer()
        // The middle line of the words, as the hairline under it.
        track.frame         = CGRect(x: rule.lowerBound, y: (bounds.midY - 1).rounded(), width: rule.upperBound - rule.lowerBound, height: 2)
        track.masksToBounds = true

        let length = min(track.bounds.width * 0.6, 140)
        let glow   = CAGradientLayer()
        glow.startPoint = CGPoint(x: isLeading ? 1 : 0, y: 0.5)
        glow.endPoint   = CGPoint(x: isLeading ? 0 : 1, y: 0.5)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            glow.colors = [color.withAlphaComponent(0), color.withAlphaComponent(0.9), color.withAlphaComponent(0)].map(\.cgColor)
        }
        glow.locations = [0, 0.75, 1]
        glow.bounds    = CGRect(x: 0, y: 0, width: length, height: 2)
        glow.position  = CGPoint(x: isLeading ? -length : track.bounds.width + length, y: 1)
        glow.opacity   = 0
        track.addSublayer(glow)

        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue      = isLeading ? track.bounds.width + length / 2 : -length / 2
        move.toValue        = isLeading ? -length / 2 : track.bounds.width + length / 2
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values   = [1, 1, 0]
        fade.keyTimes = [0, 0.45, 1]
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.beginTime  = glow.convertTime(CACurrentMediaTime(), from: nil) + Self.duration * Self.leaving
        group.duration   = Self.duration * (1 - Self.leaving)
        glow.add(group, forKey: "leave")
        return track
    }
}
#endif
