#if os(macOS)
import AppKit

/// The chevron of a line that opens, which points down while it is open.
///
/// The arrow is a layer of its own: AppKit owns a view's layer, and turning the view itself first puts it back upright.
/// The arrow always has the angle it is to end at, and a turn starts from the one it is seen at, so a line opened and
/// closed faster than it turns goes back from wherever it had got to.
@MainActor
final class DisclosureChevron: NSView {

    static let turnDuration: CFTimeInterval = 0.2

    private static let turnKey   = "turn"
    private static let anglePath = "transform.rotation.z"

    private let arrow = CALayer()

    /// What the picture was drawn for. AppKit tells of the screen and the appearance again each time the chat goes to its
    /// other place in the window, with nothing changed.
    private var drawn: (scale: CGFloat, color: NSColor)?

    private(set) var isOpen = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(arrow)
        // The row's expanded state speaks for it.
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Points the arrow down or to the right. Told again what it shows already, it goes on turning.
    func show(isOpen: Bool, animated: Bool) {
        guard animated else {
            self.isOpen = isOpen
            place(at: angle)
            arrow.removeAnimation(forKey: Self.turnKey)
            return
        }
        guard isOpen != self.isOpen else { return }

        let seen     = seenAngle
        let isMoving = turn != nil
        self.isOpen  = isOpen
        place(at: angle)

        let turn = CABasicAnimation(keyPath: Self.anglePath)
        turn.fromValue      = seen
        turn.toValue        = angle
        turn.duration       = Self.turnDuration
        turn.timingFunction = CAMediaTimingFunction(name: isMoving ? .easeOut : .easeInEaseOut)
        arrow.add(turn, forKey: Self.turnKey)
    }

    /// The turn under way.
    var turn: CABasicAnimation? { arrow.animation(forKey: Self.turnKey) as? CABasicAnimation }

    /// The angle it rests at. The layer's y runs up: down is a quarter turn clockwise.
    var angle: CGFloat { isOpen ? -.pi / 2 : 0 }

    /// The angle on the screen, partway through a turn.
    var seenAngle: CGFloat {
        guard turn != nil, let seen = arrow.presentation()?.value(forKeyPath: Self.anglePath) as? NSNumber else { return angle }

        return CGFloat(seen.doubleValue)
    }

    private func place(at angle: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arrow.setValue(angle, forKeyPath: Self.anglePath)
        CATransaction.commit()
    }

    // MARK: Its picture

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arrow.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        draw()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        draw()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        draw()
    }

    private func draw() {
        let scale = window?.backingScaleFactor ?? 2
        effectiveAppearance.performAsCurrentDrawingAppearance {
            guard let color = NSColor.tertiaryLabelColor.usingColorSpace(.sRGB) else { return }
            if let drawn, drawn == (scale, color) { return }

            drawn = (scale, color)
            // The symbol takes a colour's opacity twice, so the layer has it.
            let configuration = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [color.withAlphaComponent(1)]))
            guard let image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration) else { return }

            // Drawn here and now, in this appearance's colour: a layer draws an image when it is shown, in any.
            var pixels = CGRect(origin: .zero, size: image.size).applying(CGAffineTransform(scaleX: scale, y: scale))
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            arrow.bounds        = CGRect(origin: .zero, size: image.size)
            arrow.contentsScale = scale
            arrow.opacity       = Float(color.alphaComponent)
            arrow.contents      = image.cgImage(forProposedRect: &pixels, context: nil, hints: nil)
            CATransaction.commit()
        }
    }

    /// Its press goes to the row.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
#endif
