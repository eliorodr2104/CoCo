#if os(macOS)
import AppKit

/// A small button of the transcript: an icon, with words or not. One that copies says so once it has.
@MainActor
final class ActionPill: NSButton {

    var symbolName = "doc.on.doc" {
        didSet { if symbolName != oldValue { restyle() } }
    }

    var label = "Copy" {
        didSet { if label != oldValue { restyle() } }
    }

    var symbolSize: CGFloat = 9.5 {
        didSet { if symbolSize != oldValue { restyle() } }
    }

    /// Whether it has a ground at rest, where nothing else says it is a button.
    var isFilled = false {
        didSet { if isFilled != oldValue { wash() } }
    }

    /// A colour of its own, for the one button that matters; nil for the labels' own.
    var tint: NSColor? {
        didSet { if tint != oldValue { restyle() } }
    }

    /// Whether the keyboard has reached it.
    var isOutlined = false {
        didSet { if isOutlined != oldValue { wash() } }
    }

    /// Without words it is only the icon, for a small corner.
    var showsTitle = true {
        didSet { if showsTitle != oldValue { restyle() } }
    }

    private(set) var isCopied = false
    private var isHovered = false
    private var hoverArea: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered          = false
        wantsLayer          = true
        layer?.cornerCurve  = .continuous
        imagePosition       = .imageLeading
        imageHugsTitle      = true
        alignment           = .center
        // The row's own Copy action speaks for it to VoiceOver.
        setAccessibilityElement(false)
        restyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    /// Crosses over to the other state, the new icon growing into place. Core Animation plays it: a symbol
    /// effect would leave RenderBox drawing at every frame for the rest of the process.
    func setCopied(_ copied: Bool) {
        guard copied != isCopied else { return }

        isCopied = copied
        restyle()
        guard window != nil, let layer else { return }

        let fade = CATransition()
        fade.type     = .fade
        fade.duration = 0.18
        layer.add(fade, forKey: "copied")
        guard copied, !MotionPreferences.reducesMotion else { return }

        let middle = CGPoint(x: layer.bounds.midX, y: layer.bounds.midY)
        var small  = CATransform3DMakeTranslation(-middle.x, -middle.y, 0)
        small      = CATransform3DConcat(small, CATransform3DMakeScale(0.9, 0.9, 1))
        small      = CATransform3DConcat(small, CATransform3DMakeTranslation(middle.x, middle.y, 0))
        let spring = CASpringAnimation(keyPath: "transform")
        spring.fromValue = NSValue(caTransform3D: small)
        spring.toValue   = NSValue(caTransform3D: CATransform3DIdentity)
        spring.stiffness = 420
        spring.damping   = 18
        spring.duration  = spring.settlingDuration
        layer.add(spring, forKey: "copiedScale")
    }

    private func restyle() {
        let tint: NSColor = isCopied ? .systemGreen : self.tint ?? (isHovered ? .labelColor : .secondaryLabelColor)
        image = NSImage(systemSymbolName: isCopied ? "checkmark" : symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: symbolSize, weight: isCopied ? .bold : .medium)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
            )
        // The symbol sits low beside the capitals.
        if showsTitle, let image { image.alignmentRect = image.alignmentRect.offsetBy(dx: 0, dy: -0.5) }
        attributedTitle = NSAttributedString(
            string    : showsTitle ? "\u{2009}" + (isCopied ? "Copied" : label) : "",
            attributes: [
                .font           : NSFont.systemFont(ofSize: 10.5, weight: .medium),
                .foregroundColor: tint,
            ]
        )
        imagePosition = showsTitle ? .imageLeading : .imageOnly
        needsDisplay  = true
        wash()
    }

    private func wash() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (tint ?? .labelColor).withAlphaComponent((isHovered ? 0.1 : isFilled ? 0.06 : 0) * (tint == nil ? 1 : 2.2)).cgColor
            layer?.borderColor     = NSColor.keyboardFocusIndicatorColor.cgColor
            layer?.borderWidth     = isOutlined ? 2 : 0
        }
    }

    /// As wide as what it shows, with room at its ends.
    var naturalWidth: CGFloat {
        guard showsTitle else { return RowGeometry.footerActionHeight }

        return ((image?.size.width ?? 0) + attributedTitle.size().width + 20).rounded(.up)
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = showsTitle ? bounds.height / 2 : CoCoRadii.mini - 1
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        wash()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard hoverArea == nil else { return }

        let area = NSTrackingArea(
            rect   : .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner  : self
        )
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        restyle()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        restyle()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
#endif
