#if os(macOS)
import AppKit

/// The words of a note on the changes. Return and Escape end it, and Shift-Return goes to another line.
final class DiffNoteText: NSTextView {

    private static let placeholder = "Write a note"

    /// The person is done writing, or went elsewhere.
    var onEnd: (() -> Void)?

    static func make() -> DiffNoteText {
        let storage   = NSTextStorage()
        let manager   = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)

        let view = DiffNoteText(frame: .zero, textContainer: container)
        view.isRichText            = false
        view.allowsUndo            = true
        view.drawsBackground       = false
        view.isVerticallyResizable = false
        view.font                  = .systemFont(ofSize: 12.5)
        view.textColor             = .labelColor
        view.textContainerInset    = .zero
        view.setAccessibilityPlaceholderValue(placeholder)
        return view
    }

    func height(forWidth width: CGFloat) -> CGFloat {
        guard let textContainer, let layoutManager else { return 0 }

        if textContainer.size.width != width {
            textContainer.size = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        }
        layoutManager.ensureLayout(for: textContainer)
        return max(16, layoutManager.usedRect(for: textContainer).height).rounded(.up)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, let font else { return }

        Self.placeholder.draw(at: .zero, withAttributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor])
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }

    override func insertNewline(_ sender: Any?) {
        if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
            insertNewlineIgnoringFieldEditor(sender)
        } else {
            leave()
        }
    }

    override func cancelOperation(_ sender: Any?) {
        leave()
    }

    override func insertTab(_ sender: Any?) {
        window?.selectNextKeyView(sender)
    }

    override func insertBacktab(_ sender: Any?) {
        window?.selectPreviousKeyView(sender)
    }

    /// The lines take the keyboard back.
    private func leave() {
        window?.makeFirstResponder(superview?.superview)
    }

    override func resignFirstResponder() -> Bool {
        let resigns = super.resignFirstResponder()
        if resigns { onEnd?() }
        return resigns
    }
}
#endif
