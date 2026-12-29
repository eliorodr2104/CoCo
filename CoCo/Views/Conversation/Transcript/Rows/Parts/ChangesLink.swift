#if os(macOS)
import AppKit

/// `4 files +3 −3` after how the last turn ended: what is not committed in the project, which a press shows over the
/// composer.
@MainActor
final class ChangesLink: NSButton {

    /// Where the words are now, with a picture of them.
    var origin: QuoteOrigin? { QuoteOrigin(words: self, hasPicture: true) }

    private var git : GitSummary?
    private var font_ = NSFont.systemFont(ofSize: 11)
    private var isHovered = false { didSet { if isHovered != oldValue { restyle() } } }
    private var hoverArea: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        wantsLayer = true
        setAccessibilityElement(true)
        toolTip = "Show what is not committed in this project, whoever changed it"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func show(_ git: GitSummary, font: NSFont) {
        guard git != self.git || font != font_ else { return }

        self.git = git
        font_    = font
        restyle()
        setAccessibilityLabel("\(files(of: git)) not committed, \(git.additions) lines added, \(git.deletions) removed")
        setFrameSize(CGSize(width: attributedTitle.size().width.rounded(.up) + 2, height: RowGeometry.footerActionHeight))
    }

    private func files(of git: GitSummary) -> String {
        git.files == 1 ? "1 file" : "\(git.files) files"
    }

    private func restyle() {
        guard let git else { return }

        let words = NSMutableAttributedString(string: files(of: git), attributes: [
            .font: font_, .foregroundColor: isHovered ? NSColor.labelColor : TranscriptColors.quoteText,
        ])
        for (sign, count, color) in [("+", git.additions, TranscriptColors.added), ("−", git.deletions, TranscriptColors.alert)] where count > 0 {
            words.append(NSAttributedString(string: " \(sign)\(count)", attributes: [.font: font_, .foregroundColor: color]))
        }
        attributedTitle = words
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
