#if os(macOS)
import AppKit
import QuartzCore

/// Draws a row of boxes and their light with Core Animation. A box that is turned on gives a little, rounds off like a
/// drop, and takes in light from under it that runs up both of its sides. Boxes that are on are joined by one root,
/// in the colour of each where it reaches it. Nothing here goes on moving once it is there.
final class SidebarBoxLightView: NSView {

    struct Box: Equatable {

        let id           : SidebarFilterValue
        let frame        : CGRect
        let color        : CGColor
        let isChosen     : Bool
        let isHighlighted: Bool
    }

    struct Look: Equatable {

        /// The colour of words, for the boxes that are off.
        let ink    : CGColor
        let isDark : Bool
        let isStill: Bool
    }

    private struct Parts {

        let whole = CALayer()
        let base  = CAShapeLayer()
        let glow  = CAGradientLayer()
        let mask  = CAShapeLayer()
        let rim   = CAShapeLayer()
    }

    private static let restRadius  : CGFloat = 10
    private static let chosenRadius: CGFloat = 16

    private var parts: [SidebarFilterValue: Parts] = [:]
    private var boxes: [Box] = []
    private var look : Look?
    private var root : CALayer?

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer           = true
        layer?.masksToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The root is as large as the view, which has no size yet when it is first shown.
    override func setFrameSize(_ size: NSSize) {
        let isResized = size != frame.size
        super.setFrameSize(size)
        guard isResized, let look else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        join(boxes.filter(\.isChosen), look: look, grows: false)
        CATransaction.commit()
    }

    /// For the tests.
    var isJoined: Bool { root.map { !$0.bounds.isEmpty } ?? false }
    var isMoving: Bool {
        parts.values.contains { part in
            [part.whole, part.base, part.glow, part.mask, part.rim].contains { $0.animationKeys()?.isEmpty == false }
        }
    }

    var isSpringing: Bool {
        parts.values.contains { $0.whole.animation(forKey: "give") != nil }
    }

    func show(
        _ boxes: [Box],
        look   : Look
    ) {
        guard boxes != self.boxes || look != self.look else { return }

        let old     = Dictionary(uniqueKeysWithValues: self.boxes.map { ($0.id, $0) })
        let isFirst = self.look == nil
        let isMoved = old.values.map(\.frame) != boxes.map(\.frame)
        let wasOn   = self.boxes.filter(\.isChosen).map(\.id)
        let isRelit = self.look != look
        self.boxes  = boxes
        self.look   = look

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for box in boxes {
            let part = parts[box.id] ?? makeParts(for: box.id)
            draw(box, in: part, was: isFirst ? nil : old[box.id], look: look)
        }
        let on = boxes.filter(\.isChosen)
        if on.map(\.id) != wasOn || isRelit || isMoved {
            join(on, look: look, grows: !isFirst && !look.isStill && on.map(\.id) != wasOn)
        }
        CATransaction.commit()
    }

    // MARK: Boxes

    private func makeParts(for id: SidebarFilterValue) -> Parts {
        let part = Parts()
        part.glow.type = .radial
        part.glow.mask = part.mask
        part.rim.fillColor     = nil
        part.rim.lineCap       = .round
        part.rim.shadowOffset  = .zero
        for piece in [part.base, part.glow, part.rim] {
            part.whole.addSublayer(piece)
        }
        layer?.addSublayer(part.whole)
        parts[id] = part
        return part
    }

    private func draw(
        _ box: Box,
        in part: Parts,
        was old: Box?,
        look   : Look
    ) {
        let bounds = CGRect(origin: .zero, size: box.frame.size)
        part.whole.bounds   = bounds
        part.whole.position = CGPoint(x: box.frame.midX, y: box.frame.midY)
        for piece in [part.base, part.glow, part.mask, part.rim] {
            piece.frame = bounds
        }

        // Light comes from under the box, where its root is, and leaves its sign and count on the plain ground.
        part.glow.startPoint = CGPoint(x: 0.5, y: 1.05)
        part.glow.endPoint   = CGPoint(x: 1.12, y: 0.12)
        let strength: CGFloat = look.isDark ? 0.46 : 0.24
        part.glow.colors     = [strength, strength * 0.34, 0].compactMap { box.color.copy(alpha: $0) }
        part.rim.strokeColor   = box.color
        // Where the keys are has to show on a box that is on as well.
        part.rim.lineWidth     = box.isHighlighted ? 2.5 : SidebarBranch.lineWidth
        part.rim.shadowColor   = box.color
        part.rim.shadowRadius  = 4
        part.rim.shadowOpacity = look.isDark ? 0.6 : 0.25

        let outline = SidebarBoxRoot.outline(
            bounds.insetBy(dx: 0.75, dy: 0.75),
            radius: box.isChosen ? Self.chosenRadius : Self.restRadius
        )
        let turns  = old.map { $0.isChosen != box.isChosen } ?? false
        let moves  = turns && !look.isStill
        // A short fade is not motion.
        let fade   = CABasicAnimation()
        fade.duration       = look.isStill ? 0.12 : 0.24
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        let spring = CASpringAnimation(perceptualDuration: 0.42, bounce: 0.42)

        for piece in [part.base, part.mask, part.rim] {
            set(piece, "path", to: outline, with: moves ? spring : nil)
        }
        set(part.base, "fillColor", to: ground(of: box, look: look), with: old == nil ? nil : fade)
        set(part.base, "strokeColor", to: look.ink.copy(alpha: box.isHighlighted && !box.isChosen ? 0.5 : 0), with: old == nil ? nil : fade)
        set(part.glow, "opacity", to: box.isChosen ? 1 : 0, with: turns ? fade : nil)
        set(part.rim, "opacity", to: box.isChosen ? 1 : 0, with: turns ? fade : nil)
        guard moves else { return }

        let give = CASpringAnimation(perceptualDuration: 0.42, bounce: 0.5)
        give.keyPath   = "transform.scale"
        give.fromValue = box.isChosen ? 0.92 : 0.97
        give.toValue   = 1
        give.duration  = give.settlingDuration
        part.whole.add(give, forKey: "give")
        guard box.isChosen else { return }

        for (key, from, to) in [("strokeStart", 0.5, 0.0), ("strokeEnd", 0.5, 1.0)] {
            let climb = CABasicAnimation(keyPath: key)
            climb.fromValue      = from
            climb.toValue        = to
            climb.duration       = 0.42
            climb.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
            part.rim.add(climb, forKey: key)
        }
    }

    /// By day a box that is lit is brighter than the panel, or its light would only make it grey.
    private func ground(
        of box: Box,
        look  : Look
    ) -> CGColor? {
        if box.isChosen, !look.isDark {
            return CGColor(gray: 1, alpha: box.isHighlighted ? 0.9 : 0.65)
        }
        return look.ink.copy(alpha: box.isHighlighted ? 0.09 : 0.055)
    }

    /// Sets it for good, and with `animation` goes there from what is on screen now.
    private func set(
        _ layer       : CALayer,
        _ key         : String,
        to value      : Any?,
        with animation: CABasicAnimation?
    ) {
        if let animation = animation?.copy() as? CABasicAnimation {
            animation.keyPath   = key
            animation.fromValue = (layer.presentation() ?? layer).value(forKeyPath: key)
            animation.toValue   = value
            if let spring = animation as? CASpringAnimation {
                spring.duration = spring.settlingDuration
            }
            layer.add(animation, forKey: key)
        }
        layer.setValue(value, forKeyPath: key)
    }

    // MARK: Root

    private func join(
        _ boxes: [Box],
        look   : Look,
        grows  : Bool
    ) {
        if let root {
            self.root = nil
            if grows {
                fadeOut(root)
            } else {
                root.removeFromSuperlayer()
            }
        }
        guard let path = SidebarBoxRoot.path(joining: boxes.map(\.frame)) else { return }

        // Every colour is whole at its own box, and turns into the next on the way there.
        let light = CAGradientLayer()
        light.frame      = bounds
        light.startPoint = CGPoint(x: 0, y: 0.5)
        light.endPoint   = CGPoint(x: 1, y: 0.5)
        light.colors     = boxes.map(\.color)
        light.locations  = boxes.map { NSNumber(value: $0.frame.midX / max(bounds.width, 1)) }
        let line = CAShapeLayer()
        line.frame       = bounds
        line.path        = path
        line.fillColor   = nil
        line.strokeColor = .black
        line.lineWidth   = SidebarBranch.lineWidth
        line.lineCap     = .round
        light.mask       = line

        let root = CALayer()
        root.frame         = bounds
        root.shadowColor   = boxes.first?.color
        root.shadowOffset  = .zero
        root.shadowRadius  = 3
        root.shadowOpacity = look.isDark ? 0.55 : 0.2
        root.addSublayer(light)
        layer?.insertSublayer(root, at: 0)
        self.root = root
        guard grows else { return }

        let growth = CABasicAnimation(keyPath: "strokeEnd")
        growth.fromValue      = 0
        growth.toValue        = 1
        growth.duration       = 0.42
        growth.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
        line.add(growth, forKey: "growth")
        run(along: path, in: root, look: look)
    }

    private func fadeOut(_ layer: CALayer) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak layer] in layer?.removeFromSuperlayer() }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue   = 0
        fade.duration  = 0.16
        layer.opacity  = 0
        layer.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    /// A glint that goes once along a root as it grows.
    private func run(
        along path: CGPath,
        in root   : CALayer,
        look      : Look
    ) {
        let glint = CAShapeLayer()
        glint.frame       = bounds
        glint.path        = path
        glint.fillColor   = nil
        glint.strokeColor = CGColor(gray: 1, alpha: look.isDark ? 0.9 : 0.75)
        glint.lineWidth   = SidebarBranch.lineWidth
        glint.lineCap     = .round
        glint.opacity     = 0
        root.addSublayer(glint)

        let head = CABasicAnimation(keyPath: "strokeEnd")
        head.fromValue = 0
        head.toValue   = 1.25
        let tail = CABasicAnimation(keyPath: "strokeStart")
        tail.fromValue = -0.25
        tail.toValue   = 1
        let light = CABasicAnimation(keyPath: "opacity")
        light.fromValue = 1
        light.toValue   = 0
        let way = CAAnimationGroup()
        way.animations     = [head, tail, light]
        way.duration       = 0.6
        way.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak glint] in glint?.removeFromSuperlayer() }
        glint.add(way, forKey: "way")
        CATransaction.commit()
    }
}
#endif
