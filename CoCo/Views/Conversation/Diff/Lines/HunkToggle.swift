#if os(macOS)
import AppKit

/// Says that the person has looked at one hunk, at the end of the line over it. As `ReviewedToggle` for a file.
final class HunkToggle: NSButton {

    static let gap: CGFloat = 12

    private var isReviewed = false
    private var showsWord  = true
    private var accent     = NSColor.controlAccentColor
    private var place      = ""
    private var isHovered  = false { didSet { if isHovered != oldValue { restyle() } } }
    private var hoverArea: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered     = false
        imagePosition  = .imageLeading
        imageHugsTitle = true
        setButtonType(.momentaryChange)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    /// `place` is where its lines are, for those who do not see them. Asked for the same again, as at every step of
    /// a scroll, it stays as it is.
    func show(isReviewed: Bool, showsWord: Bool, accent: NSColor, place: String) {
        guard isReviewed != self.isReviewed || showsWord != self.showsWord || accent != self.accent || place != self.place else { return }

        self.place      = place
        self.isReviewed = isReviewed
        self.showsWord  = showsWord
        self.accent     = accent
        toolTip         = isReviewed ? "Mark as not reviewed" : "Mark these lines as reviewed, until they change again"
        setAccessibilityLabel("Reviewed, \(place)")
        setAccessibilityRole(.checkBox)
        setAccessibilityValue(isReviewed ? 1 : 0)
        restyle()
    }

    private func restyle() {
        let ink = isReviewed || isHovered ? NSColor.labelColor : .secondaryLabelColor
        image = NSImage(systemSymbolName: isReviewed ? "checkmark.circle.fill" : "circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 11, weight: .regular).applying(.preferringMonochrome())
            )
        contentTintColor = isReviewed ? accent : ink
        attributedTitle = NSAttributedString(
            string    : showsWord ? " Reviewed" : "",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: ink]
        )
        imagePosition = showsWord ? .imageLeading : .imageOnly
        setFrameSize(CGSize(width: showsWord ? 76 : 22, height: 22))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard hoverArea == nil else { return }

        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }

    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
#endif
