#if os(macOS)
import AppKit

extension ComposerTextView {

    // MARK: Pieces among the words

    /// The pieces in the text, in the order they are read.
    var pieces: [MessageQuote] {
        attachments.map(\.attachment.piece)
    }

    private var attachments: [(attachment: PieceAttachment, place: Int)] {
        guard let textStorage else { return [] }

        var found: [(PieceAttachment, Int)] = []
        textStorage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: textStorage.length)) { value, range, _ in
            if let attachment = value as? PieceAttachment { found.append((attachment, range.location)) }
        }
        return found
    }

    private var plainAttributes: [NSAttributedString.Key: Any] {
        [.font: font ?? .systemFont(ofSize: ComposerScrollView.pointSize), .foregroundColor: NSColor.textColor]
    }

    /// `text` with a piece in the place of each of its marks.
    func composed(_ text: String, with pieces: [MessageQuote]) -> NSAttributedString {
        let result = NSMutableAttributedString()
        var left   = pieces[...]
        for (index, part) in text.split(separator: PromptPieces.mark, omittingEmptySubsequences: false).enumerated() {
            if index > 0, let piece = left.popFirst() {
                result.append(PieceAttachment(piece).string(with: plainAttributes))
            }
            result.append(NSAttributedString(string: String(part), attributes: plainAttributes))
        }
        return result
    }

    /// Puts `piece` where it was let go, or at the insertion point: a line of code among the words, a longer one
    /// on a line of its own. The insertion point goes right after it, to write on.
    func insert(_ piece: MessageQuote, at point: CGPoint?) {
        if hasMarkedText() { unmarkText() }
        let text  = string as NSString
        let range = point.map { NSRange(location: insertionIndex(at: $0), length: 0) } ?? selectedRange()
        let before = range.location > 0 ? text.character(at: range.location - 1) : 0x0A
        let after  = NSMaxRange(range) < text.length ? text.character(at: NSMaxRange(range)) : 0

        let isInline = PromptPieces.isInline(piece)
        let isSpace: (unichar) -> Bool = { Unicode.Scalar($0).map(CharacterSet.whitespacesAndNewlines.contains) ?? false }
        let lead  = isInline ? (isSpace(before) ? "" : " ") : (before == 0x0A ? "" : "\n")
        let trail = isInline ? (isSpace(after) ? "" : " ") : (after == 0x0A ? "" : "\n")
        let whole = NSMutableAttributedString(string: lead, attributes: plainAttributes)
        whole.append(PieceAttachment(piece).string(with: plainAttributes))
        whole.append(NSAttributedString(string: trail, attributes: plainAttributes))
        guard shouldChangeText(in: range, replacementString: whole.string) else { return }

        textStorage?.replaceCharacters(in: range, with: whole)
        didChangeText()
        // Past what was there already in place of the trail.
        setSelectedRange(NSRange(location: range.location + whole.length + (trail.isEmpty ? 1 : 0), length: 0))
        typingAttributes = plainAttributes
        scrollRangeToVisible(selectedRange())
        window?.makeFirstResponder(self)
    }

    /// Takes out marks that lost their piece, as pasted ones have none.
    func dropOrphanMarks() {
        guard let textStorage, string.contains(PromptPieces.mark) else { return }

        for place in stride(from: textStorage.length - 1, through: 0, by: -1)
        where (textStorage.string as NSString).character(at: place) == 0xFFFC
            && !(textStorage.attribute(.attachment, at: place, effectiveRange: nil) is PieceAttachment) {
            textStorage.deleteCharacters(in: NSRange(location: place, length: 1))
        }
    }

    // MARK: Where things are

    /// The place between two characters nearest `point`, in SwiftUI's global space.
    private func insertionIndex(at point: CGPoint) -> Int {
        guard let window else { return selectedRange().location }

        return characterIndexForInsertion(at: convert(CGPoint(x: point.x, y: window.frame.height - point.y), from: nil))
    }

    /// Where the piece is drawn, in SwiftUI's global space; nil when it is not in the text or not in sight.
    func frame(ofPiece id: MessageQuote.ID) -> CGRect? {
        guard let window, let layoutManager, let textContainer,
              let place = attachments.first(where: { $0.attachment.piece.id == id })?.place else { return nil }

        let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(location: place, length: 1), actualCharacterRange: nil)
        let shown  = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
            .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
            .intersection(visibleRect)
        guard shown.width > 1, shown.height > 1 else { return nil }

        let inWindow = convert(shown, to: nil)
        return CGRect(x: inWindow.minX, y: window.frame.height - inWindow.maxY, width: inWindow.width, height: inWindow.height)
    }

    /// Shows where a piece held at `point` would go, or no more.
    func showInsertion(at point: CGPoint?) {
        let index = point.map(insertionIndex)
        guard index != pieceInsertion else { return }

        pieceInsertion = index
        needsDisplay   = true
    }

    /// Keeps the piece on its way here blank until its picture lands on it, then lets it come in.
    func showArriving(_ id: MessageQuote.ID?) {
        for (attachment, _) in attachments {
            (attachment.attachmentCell as? PieceCell)?.isBlank = attachment.piece.id == id
        }
        if id == nil, !MotionPreferences.reducesMotion {
            let fade = CATransition()
            fade.type     = .fade
            fade.duration = 0.2
            layer?.add(fade, forKey: "piece")
        }
        needsDisplay = true
    }

    func drawInsertion() {
        guard let pieceInsertion, pieceInsertion <= (textStorage?.length ?? 0), let window else { return }

        let onScreen = firstRect(forCharacterRange: NSRange(location: pieceInsertion, length: 0), actualRange: nil)
        let place    = convert(window.convertFromScreen(onScreen), from: nil)
        let height   = min(max(place.height, 17), 22)
        insertionPointColor.setFill()
        NSBezierPath(
            roundedRect: NSRect(x: max(0, place.minX - 1), y: place.maxY - height, width: 3, height: height),
            xRadius    : 1.5,
            yRadius    : 1.5
        ).fill()
    }

    // MARK: Copying

    /// What is copied out of the field is text everywhere: a piece goes as it would be sent.
    override func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        let selected = attributedString().attributedSubstring(from: selectedRange())
        guard selected.string.contains(PromptPieces.mark) else { return super.writeSelection(to: pboard, types: types) }

        var chosen: [MessageQuote] = []
        selected.enumerateAttribute(.attachment, in: NSRange(location: 0, length: selected.length)) { value, _, _ in
            if let attachment = value as? PieceAttachment { chosen.append(attachment.piece) }
        }
        pboard.declareTypes([.string], owner: nil)
        return pboard.setString(PromptPieces.written(selected.string, with: chosen), forType: .string)
    }
}
#endif
