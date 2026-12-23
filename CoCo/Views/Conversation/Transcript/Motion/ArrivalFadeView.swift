#if os(macOS)
import AppKit
import QuartzCore

/// The words of an answer coming in: a cover in the ground's colour is drawn off them, line by line.
///
/// The row draws its text once, whole, and this only uncovers it, so nothing is pictured or drawn per frame
/// and text that moves meanwhile is never shown twice. It goes as soon as the last line is in.
@MainActor
final class ArrivalFadeView: NSView {

    static let duration: CFTimeInterval = 0.42
    private static let stagger: CFTimeInterval = 0.05
    /// More lines than this at once are no longer arriving but there.
    static let lineLimit = 24

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        let root = CALayer()
        root.isGeometryFlipped = true
        layer      = root
        wantsLayer = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Uncovers `lines`, in the view's own coordinates, and takes the view away.
    func play(
        _ lines: [CGRect],
        ground : NSColor
    ) {
        guard let root = layer else { return removeFromSuperview() }

        var colors: [CGColor] = []
        effectiveAppearance.performAsCurrentDrawingAppearance {
            colors = [ground.withAlphaComponent(0).cgColor, ground.cgColor]
        }
        let now = root.convertTime(CACurrentMediaTime(), from: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated { self?.removeFromSuperview() }
        }
        for (index, line) in lines.enumerated() {
            let cover = CAGradientLayer()
            cover.frame      = line
            cover.startPoint = CGPoint(x: 0, y: 0.5)
            cover.endPoint   = CGPoint(x: 1, y: 0.5)
            cover.colors     = colors
            // Drawn off to the right.
            cover.locations  = [1, 1.6]
            root.addSublayer(cover)

            let uncover = CABasicAnimation(keyPath: "locations")
            uncover.fromValue      = [-0.6, 0]
            uncover.toValue        = [1, 1.6]
            uncover.duration       = Self.duration
            uncover.beginTime      = now + Double(index) * Self.stagger
            uncover.fillMode       = .backwards
            uncover.timingFunction = CAMediaTimingFunction(name: .easeOut)
            cover.add(uncover, forKey: "arrival")
        }
        CATransaction.commit()
    }
}
#endif
