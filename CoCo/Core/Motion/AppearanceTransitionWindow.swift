#if os(macOS)
import AppKit

/// Picture of a window laid exactly over it while something changes underneath. It takes no
/// clicks and no focus, and moves with the window it covers.
class AppearanceTransitionWindow: NSWindow {

    private static let openingDuration: CFTimeInterval = 0.65
    private static let fadeDuration   : CFTimeInterval = 0.15

    let picture = CALayer()

    init(
        covering window: NSWindow,
        picture image  : CGImage
    ) {
        super.init(
            contentRect: window.frame,
            styleMask  : .borderless,
            backing    : .buffered,
            defer      : false
        )
        isReleasedWhenClosed = false
        isOpaque             = false
        backgroundColor      = .clear
        hasShadow            = false
        ignoresMouseEvents   = true
        animationBehavior    = .none
        collectionBehavior   = [.fullScreenAuxiliary, .ignoresCycle, .transient]

        picture.contents      = image
        picture.contentsScale = window.backingScaleFactor
        let view = NSView(frame: CGRect(origin: .zero, size: window.frame.size))
        view.layer      = picture
        view.wantsLayer = true
        view.setAccessibilityElement(false)
        contentView = view

        window.addChildWindow(self, ordered: .above)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Opens a circular hole in the picture until nothing of it is left. `origin` is on the screen.
    func open(
        from origin: CGPoint,
        radius     : CGFloat
    ) {
        let hole   = CAShapeLayer()
        let center = CGPoint(x: origin.x - frame.minX, y: origin.y - frame.minY)
        hole.frame         = picture.bounds
        hole.contentsScale = picture.contentsScale
        hole.fillRule      = .evenOdd
        hole.path          = path(around: center, radius: radius)
        picture.mask       = hole

        let opening = CABasicAnimation(keyPath: "path")
        opening.fromValue      = path(around: center, radius: 0.5)
        opening.duration       = Self.openingDuration
        opening.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.4, 1)
        hole.add(opening, forKey: "opening")
    }

    /// Everything but a circle.
    private func path(
        around center: CGPoint,
        radius       : CGFloat
    ) -> CGPath {
        let path = CGMutablePath()
        path.addRect(picture.bounds)
        path.addEllipse(in: CGRect(origin: center, size: .zero).insetBy(dx: -radius, dy: -radius))
        return path
    }

    func fadeOut() {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue  = 1
        fade.duration   = Self.fadeDuration
        contentView?.layer?.opacity = 0
        contentView?.layer?.add(fade, forKey: "fade")
    }

    /// Lets go of the picture as well, which can be tens of megabytes.
    func remove() {
        picture.removeAllAnimations()
        picture.mask     = nil
        picture.contents = nil
        parent?.removeChildWindow(self)
        close()
    }
}
#endif
