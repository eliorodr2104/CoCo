#if os(macOS)
import AppKit

/// A piece of the chat standing among the words of a prompt as one of their characters.
final class PieceAttachment: NSTextAttachment {

    let piece: MessageQuote

    init(_ piece: MessageQuote) {
        self.piece = piece
        super.init(data: nil, ofType: nil)
        attachmentCell = PromptPieces.isInline(piece) ? PieceCell(inline: piece) : PieceCell(block: piece)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    /// The character, in the field's own font so the line it is on keeps its height.
    func string(with attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let string = NSMutableAttributedString(attachment: self)
        string.addAttributes(attributes, range: NSRange(location: 0, length: string.length))
        string.addAttribute(.toolTip, value: String(piece.text.prefix(600)), range: NSRange(location: 0, length: string.length))
        return string
    }
}
#endif
