#if os(macOS)
import AppKit

/// A note under the line it is about: a thin light at its side, what was written, and a way to take it off.
final class DiffNoteView: NSView, NSTextViewDelegate {

    private static let inset  = NSEdgeInsets(top: 9, left: 13, bottom: 11, right: 24)

    let text = DiffNoteText.make()
    private let bar    = CALayer()
    private let remove = ActionPill(frame: .zero)

    var onWrite : ((String) -> Void)?
    var onRemove: (() -> Void)?

    var accent = NSColor.controlAccentColor { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer        = true
        bar.cornerRadius  = 0.75
        layer?.addSublayer(bar)
        text.delegate     = self
        addSubview(text)
        remove.symbolName = "xmark"
        remove.showsTitle = false
        remove.toolTip    = "Remove the note"
        remove.target     = self
        remove.action     = #selector(takeOff)
        remove.setAccessibilityElement(true)
        remove.setAccessibilityLabel("Remove the note")
        addSubview(remove)
        text.onEnd = { [weak self] in
            guard let self, text.string.allSatisfy(\.isWhitespace) else { return }

            onRemove?()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func show(_ note: DiffNote) {
        if text.string != note.text { text.string = note.text }
        text.setAccessibilityLabel(note.number.map { "Note on line \($0)" } ?? "Note")
    }

    func height(forWidth width: CGFloat) -> CGFloat {
        text.height(forWidth: max(40, width - Self.inset.left - Self.inset.right)) + Self.inset.top + Self.inset.bottom
    }

    override func layout() {
        super.layout()
        let inset = Self.inset
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bar.frame = CGRect(x: 0, y: inset.top - 2, width: 1.5, height: bounds.height - inset.top - inset.bottom + 4)
        CATransaction.commit()
        text.frame   = CGRect(x: inset.left, y: inset.top, width: bounds.width - inset.left - inset.right, height: bounds.height - inset.top - inset.bottom)
        remove.frame = CGRect(x: bounds.width - 18, y: inset.top - 1, width: 18, height: 18)
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        bar.backgroundColor = accent.cgColor
    }

    func textDidChange(_ notification: Notification) {
        onWrite?(text.string)
    }

    @objc private func takeOff() {
        onRemove?()
    }
}
#endif
