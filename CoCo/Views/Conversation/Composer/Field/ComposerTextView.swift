#if os(macOS)
import AppKit

/// ComposerTextView provides the composer's editing surface, keyboard bindings, indentation,
/// popup key interception, placeholder rendering, and optional ghost suggestion hint.
///
/// Main actor isolated like all AppKit views. It owns no draft state; `ComposerField` relays
/// committed edits to the SwiftUI binding.
final class ComposerTextView: NSTextView {

    /// PopupKey identifies keys offered to an active popup above the composer before editing handles them.
    enum PopupKey {

        case up
        case down
        case complete
        case run
        case close
    }

    static let indentation: String = "    "
    private static let hintGap: CGFloat = 12
    private static let escapeKeyCode: UInt16 = 53

    private static var quietColor: NSColor {
        NSColor(named: ComposerBox.quietLabel) ?? .secondaryLabelColor
    }

    var onSubmit       : (() -> Void)?
    var returnSends    : Bool = true
    var onEscape       : (() -> Void)?
    var onPopupKey     : ((PopupKey) -> Bool)?
    var onFocus        : ((Bool) -> Void)?

    /// For a field that is shown in one place after another: in the next one it goes on with the keyboard.
    var keepsFocus = false

    private var awaitsFocus = false

    /// It had the keyboard as it was taken out of its window.
    private var hadFocus = false

    var placeholder: String = "" {
        didSet {
            guard placeholder != oldValue else { return }

            setAccessibilityPlaceholderValue(placeholder)
            needsDisplay = true
        }
    }

    var placeholderHint: String = "" {
        didSet {
            if placeholderHint != oldValue {
                needsDisplay = true
            }
        }
    }

    var hidesPlaceholder: Bool = false {
        didSet {
            if hidesPlaceholder != oldValue {
                needsDisplay = true
            }
        }
    }

    var onAttach: (([AttachmentSource]) -> Void)? {
        didSet {
            if (onAttach == nil) != (oldValue == nil) {
                updateDragTypeRegistration()
            }
        }
    }

    /// Where a piece of the chat held over the field would go.
    var pieceInsertion: Int?

    private var isShowingPlaceholder: Bool = false
    private var interpretedEvent    : NSEvent?

    private var isEmpty: Bool {
        (textStorage?.length ?? 0) == 0 && !hasMarkedText()
    }

    var hintLeadingEdge: CGFloat? {
        guard !placeholderHint.isEmpty else { return nil }

        let keySize  = (placeholderHint as NSString).size(withAttributes: hintAttributes)
        let restSize = (String(localized: "to use") as NSString).size(withAttributes: hintAttributes)
        return bounds.maxX - 8 - restSize.width - 6 - keySize.width - 10
    }

    private var hintAttributes: [NSAttributedString.Key: Any] {
        [
            .font           : NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: Self.quietColor,
        ]
    }

    /// Vibrancy would wash the text out into the glass behind it.
    override var allowsVibrancy: Bool { false }

    var hasFocus: Bool { window?.firstResponder === self }

    /// Whether it has the keyboard, or takes it as soon as it is in a window again.
    var claimsFocus: Bool { hasFocus || window == nil && (hadFocus || awaitsFocus) }

    /// Takes the keyboard, as soon as it is in a window if it is not yet: a field that has only just
    /// appeared can be asked before that.
    func takeFocus() {
        awaitsFocus = window == nil
        window?.makeFirstResponder(self)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if window != nil {
            hadFocus = newWindow == nil && keepsFocus && hasFocus
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }

        // Unless the keyboard went to something else meanwhile.
        if awaitsFocus || hadFocus && window.firstResponder === window {
            takeFocus()
        }
        hadFocus = false
    }

    override func becomeFirstResponder() -> Bool {
        let accepts = super.becomeFirstResponder()
        if accepts {
            onFocus?(true)
        }
        return accepts
    }

    override func resignFirstResponder() -> Bool {
        let resigns = super.resignFirstResponder()
        if resigns {
            onFocus?(false)
        }
        return resigns
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if window?.firstResponder === self,
           flags == .command,
           event.charactersIgnoringModifiers?.lowercased() == "a" {
            // Hosts without an Edit menu (such as Xcode Previews) do not route Cmd+A automatically.
            selectAll(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        interpretedEvent = event
        defer { interpretedEvent = nil }

        super.keyDown(with: event)
    }

    override func insertNewline(_ sender: Any?) {
        if hasMarkedText() {
            // Confirm active composition instead of sending a half-composed message.
            unmarkText()
            didChangeText()
            return
        }

        if isInterpreting(.shift) || !returnSends {
            insertLineBreak()
            return
        }

        onSubmit?()
    }

    override func insertNewlineIgnoringFieldEditor(_ sender: Any?) {
        insertLineBreak()
    }

    override func doCommand(by selector: Selector) {
        if !hasMarkedText(),
           let key = popupKey(for: selector),
           onPopupKey?(key) == true {
            return
        }

        guard selector == #selector(cancelOperation(_:)),
              interpretedEvent?.keyCode == Self.escapeKeyCode,
              let onEscape,
              !hasMarkedText() else {
            super.doCommand(by: selector)
            return
        }

        onEscape()
    }

    override func insertTab(_ sender: Any?) {
        if isInterpreting(.control) {
            window?.selectNextKeyView(sender)
        } else if spansLines(selectedRange()) {
            rewriteSelectedLines { Self.indentation + $0 }
        } else {
            insertText(
                Self.indentation,
                replacementRange: selectedRange()
            )
        }
    }

    override func insertBacktab(_ sender: Any?) {
        if isInterpreting(.control) {
            window?.selectPreviousKeyView(sender)
            return
        }

        rewriteSelectedLines { line in
            if line.hasPrefix("\t") {
                return String(line.dropFirst())
            }
            let leadingSpaces = line.prefix { $0 == " " }.count
            return String(line.dropFirst(min(leadingSpaces, Self.indentation.count)))
        }
    }

    override func didChangeText() {
        super.didChangeText()
        textDidChangeShape()
    }

    override func setMarkedText(
        _ string        : Any,
        selectedRange   : NSRange,
        replacementRange: NSRange
    ) {
        super.setMarkedText(
            string,
            selectedRange   : selectedRange,
            replacementRange: replacementRange
        )
        textDidChangeShape()
    }

    /// Replaces all text from outside the keyboard, discarding pending compositions and undo history.
    func replaceText(with text: String, pieces: [MessageQuote] = []) {
        if hasMarkedText() {
            inputContext?.discardMarkedText()
            unmarkText()
        }

        string = ""
        textStorage?.setAttributedString(composed(text, with: pieces))
        undoManager?.removeAllActions(withTarget: self)
        if let textStorage {
            undoManager?.removeAllActions(withTarget: textStorage)
        }
        needsDisplay = true
        textDidChangeShape()
    }

    static func placeholderRect(
        origin      : NSPoint,
        lineHeight  : CGFloat,
        trailingEdge: CGFloat
    ) -> NSRect {
        NSRect(
            x     : origin.x,
            y     : origin.y,
            width : max(0, trailingEdge - origin.x),
            height: lineHeight
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawInsertion()

        isShowingPlaceholder = isEmpty && !placeholder.isEmpty && !hidesPlaceholder
        updateGhostHelp()
        guard isShowingPlaceholder else { return }

        let font   = self.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let origin = NSPoint(
            x: textContainerOrigin.x + (textContainer?.lineFragmentPadding ?? 0),
            y: textContainerOrigin.y
        )
        let rect = Self.placeholderRect(
            origin      : origin,
            lineHeight  : ceil(font.boundingRectForFont.height),
            trailingEdge: hintLeadingEdge.map { $0 - Self.hintGap } ?? bounds.maxX
        )

        (placeholder as NSString).draw(
            with      : rect,
            options   : [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [
                .font           : font,
                .foregroundColor: Self.quietColor,
            ]
        )
        if !placeholderHint.isEmpty {
            drawHint(at: origin)
        }
    }

    private func popupKey(for selector: Selector) -> PopupKey? {
        switch selector {
            case #selector(moveUp(_:)):
                .up
            case #selector(moveDown(_:)):
                .down
            case #selector(insertTab(_:)) where !isInterpreting(.control):
                .complete
            case #selector(insertNewline(_:)) where !isInterpreting(.shift):
                .run
            case #selector(cancelOperation(_:)) where interpretedEvent?.keyCode == Self.escapeKeyCode:
                .close
            default:
                nil
        }
    }

    private func isInterpreting(_ modifier: NSEvent.ModifierFlags) -> Bool {
        interpretedEvent?.modifierFlags.contains(modifier) ?? false
    }

    private func insertLineBreak() {
        if hasMarkedText() {
            unmarkText()
        }

        let content   = string as NSString
        let selection = selectedRange()
        let lineStart = content.lineRange(
            for: NSRange(
                location: selection.location,
                length  : 0
            )
        ).location
        let prefix    = content.substring(
            with: NSRange(
                location: lineStart,
                length  : selection.location - lineStart
            )
        )
        let indent = prefix.prefix { $0 == " " || $0 == "\t" }
        insertText(
            "\n" + indent,
            replacementRange: selection
        )
    }

    private func spansLines(_ selection: NSRange) -> Bool {
        guard selection.length > 0 else { return false }

        return (string as NSString).substring(with: selection).contains("\n")
    }

    private func rewriteSelectedLines(_ rewrite: (Substring) -> String) {
        let content   = string as NSString
        let selection = selectedRange()
        let touched   = NSRange(
            location: selection.location,
            length  : max(0, selection.length - 1)
        )
        let lineRange = content.lineRange(for: touched)
        let previous  = content.substring(with: lineRange)
        let hasBreak  = previous.hasSuffix("\n")
        let body      = hasBreak ? previous.dropLast() : Substring(previous)
        let updated   = body
            .split(
                separator               : "\n",
                omittingEmptySubsequences: false
            )
            .map(rewrite)
            .joined(separator: "\n") + (hasBreak ? "\n" : "")

        guard updated != previous,
              shouldChangeText(
                  in               : lineRange,
                  replacementString: updated
              ) else {
            return
        }

        replaceCharacters(
            in  : lineRange,
            with: updated
        )
        didChangeText()

        let updatedLength = (updated as NSString).length
        if selection.length == 0 {
            let movedLocation = selection.location + updatedLength - lineRange.length
            setSelectedRange(
                NSRange(
                    location: max(lineRange.location, movedLocation),
                    length  : 0
                )
            )
        } else {
            setSelectedRange(
                NSRange(
                    location: lineRange.location,
                    length  : updatedLength - (hasBreak ? 1 : 0)
                )
            )
        }
    }

    private func textDidChangeShape() {
        if (isEmpty && !placeholder.isEmpty) != isShowingPlaceholder {
            needsDisplay = true
        }
        (enclosingScrollView as? ComposerScrollView)?.updateHeight()
    }

    private func updateGhostHelp() {
        let help = isShowingPlaceholder && !placeholderHint.isEmpty
            ? String(localized: "Press Tab to use the suggestion")
            : nil

        if accessibilityHelp() != help {
            setAccessibilityHelp(help)
        }
    }

    private func drawHint(at origin: NSPoint) {
        let attributes = hintAttributes
        let keyText    = placeholderHint as NSString
        let labelText  = String(localized: "to use") as NSString
        let keySize    = keyText.size(withAttributes: attributes)
        let labelSize  = labelText.size(withAttributes: attributes)
        let font       = self.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let lineHeight = ceil(font.boundingRectForFont.height)
        let top        = origin.y + (lineHeight - keySize.height) / 2
        let trailing   = bounds.maxX - 8

        labelText.draw(
            at            : NSPoint(
                x: trailing - labelSize.width,
                y: top
            ),
            withAttributes: attributes
        )

        let capRect = NSRect(
            x     : trailing - labelSize.width - 6 - keySize.width - 10,
            y     : top - 1,
            width : keySize.width + 10,
            height: keySize.height + 2
        )
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(
            roundedRect: capRect,
            xRadius    : 4,
            yRadius    : 4
        ).fill()

        keyText.draw(
            at            : NSPoint(
                x: capRect.minX + 5,
                y: top
            ),
            withAttributes: attributes
        )
    }
}
#endif
