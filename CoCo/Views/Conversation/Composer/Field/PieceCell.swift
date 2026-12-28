#if os(macOS)
import AppKit

/// Draws a piece in the field: one line of code as a word of the sentence, more than one as a box as wide as the
/// text, with what it is at its top and its first lines in their colours.
final class PieceCell: NSTextAttachmentCell {

    private static let font        = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    private static let titleFont   = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
    private static let factFont    = NSFont.systemFont(ofSize: 11)
    private static let shownLines  = 6
    private static let lineHeight  : CGFloat = 17
    private static let headerHeight: CGFloat = 27
    private static let inlineHeight: CGFloat = 20
    private static let icon        : CGFloat = 13
    private static let inset       : CGFloat = 11

    private let name   : String
    private let symbol : String
    private let lines  : [NSAttributedString]
    private let count  : Int
    // Read by the layout too, which is of no actor.
    nonisolated private let isBlock: Bool
    nonisolated private let natural: CGSize

    /// Whether the picture of the piece is still on its way, and only its place is there.
    var isBlank = false

    convenience init(inline piece: MessageQuote) {
        self.init(piece, isBlock: false)
    }

    convenience init(block piece: MessageQuote) {
        self.init(piece, isBlock: true)
    }

    private init(_ piece: MessageQuote, isBlock: Bool) {
        self.isBlock = isBlock
        let language: String?
        switch piece.kind {
        case .command:
            (name, symbol, language) = ("Command", "terminal", "sh")
        case .output:
            (name, symbol, language) = ("Output", "text.alignleft", nil)
        case .code(let code, let file):
            let spec = CodeLanguageStyle.spec(for: code)
            (name, symbol, language) = (file.map { ($0 as NSString).lastPathComponent } ?? spec.displayName, spec.symbolName, code)
        case .excerpt, .passage, .failure, .comment:
            (name, symbol, language) = ("From the chat", "quote.opening", nil)
        }
        let all = piece.text.split(separator: "\n", omittingEmptySubsequences: false)
        count   = all.count
        lines   = Self.lines(all.prefix(Self.shownLines).map { String($0.prefix(240)) }, language: language)
        natural = isBlock
            ? CGSize(width: 0, height: Self.headerHeight + 16 + CGFloat(lines.count + (count > lines.count ? 1 : 0)) * Self.lineHeight)
            : CGSize(width: ((lines.first?.size().width ?? 0) + Self.icon + 20).rounded(.up), height: Self.inlineHeight)
        super.init(textCell: "")
        setAccessibilityLabel("\(name): \(piece.text.prefix(300))")
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        lines   = []
        name   = ""
        symbol  = ""
        count   = 0
        isBlock = false
        natural = .zero
        super.init(coder: coder)
    }

    /// The lines in the code blocks' own colours.
    private static func lines(_ lines: [String], language: String?) -> [NSAttributedString] {
        let source  = lines.joined(separator: "\n")
        let colored = NSMutableAttributedString(string: source, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
        if let language {
            for token in CodeTokenizer.tokens(in: source, language: language) {
                colored.addAttribute(.foregroundColor, value: TranscriptColors.syntax(token.kind), range: token.range)
            }
        }
        var start = 0
        return lines.map { line in
            let length = (line as NSString).length
            if language == "diff", let sign = line.first, "+-".contains(sign) {
                colored.addAttribute(
                    .foregroundColor,
                    value: sign == "+" ? TranscriptColors.added : TranscriptColors.alert,
                    range: NSRange(location: start, length: length)
                )
            }
            defer { start += length + 1 }
            return colored.attributedSubstring(from: NSRange(location: start, length: length))
        }
    }

    // MARK: Size

    nonisolated override func cellFrame(
        for textContainer           : NSTextContainer,
        proposedLineFragment lineFrag: NSRect,
        glyphPosition position      : NSPoint,
        characterIndex charIndex    : Int
    ) -> NSRect {
        let room = max(60, textContainer.size.width - 2 * textContainer.lineFragmentPadding)
        guard !isBlock else {
            // Some air above and below.
            return NSRect(x: 0, y: -6, width: room, height: natural.height + 10)
        }
        return NSRect(x: 0, y: -5.5, width: min(room, natural.width), height: natural.height)
    }

    override func wantsToTrackMouse() -> Bool { false }

    // MARK: Drawing

    override func draw(
        withFrame cellFrame     : NSRect,
        in controlView          : NSView?,
        characterIndex charIndex: Int,
        layoutManager           : NSLayoutManager
    ) {
        draw(withFrame: cellFrame, in: controlView)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
        let frame = isBlock ? cellFrame.insetBy(dx: 0, dy: 5) : cellFrame.insetBy(dx: 1, dy: 0)
        let path  = NSBezierPath(cgPath: CoCoRadii.path(frame, radius: isBlock ? CoCoRadii.control : CoCoRadii.mini))
        NSColor.labelColor.withAlphaComponent(isBlock ? 0.07 : 0.1).setFill()
        path.fill()
        NSColor.labelColor.withAlphaComponent(0.12).setStroke()
        path.stroke()
        guard !isBlank else { return }

        isBlock ? drawBlock(in: frame) : drawInline(in: frame)
    }

    private func drawInline(in frame: NSRect) {
        drawIcon(in: NSRect(x: frame.minX + 6, y: frame.midY - Self.icon / 2, width: Self.icon, height: Self.icon))
        draw(lines.first, in: NSRect(x: frame.minX + Self.icon + 11, y: frame.midY - 8, width: frame.width - Self.icon - 16, height: 16))
    }

    private func drawBlock(in frame: NSRect) {
        let middle = frame.minY + Self.headerHeight / 2
        drawIcon(in: NSRect(x: frame.minX + Self.inset, y: middle - Self.icon / 2, width: Self.icon, height: Self.icon))
        let label = NSAttributedString(string: name, attributes: [.font: Self.titleFont, .foregroundColor: NSColor.labelColor])
        let left = frame.minX + Self.inset + Self.icon + 6
        let facts = quiet(count == 1 ? "1 line" : "\(count) lines")
        let width = min(label.size().width.rounded(.up), frame.width - 120)
        draw(label, in: NSRect(x: left, y: middle - 7.5, width: width, height: 16))
        draw(facts, in: NSRect(x: left + width + 8, y: middle - 7, width: 90, height: 16))
        NSColor.labelColor.withAlphaComponent(0.08).setFill()
        NSRect(x: frame.minX, y: frame.minY + Self.headerHeight, width: frame.width, height: 1).fill(using: .sourceOver)

        var y = frame.minY + Self.headerHeight + 8
        for line in lines + (count > lines.count ? [quiet("… \(count - lines.count) more")] : []) {
            draw(line, in: NSRect(x: frame.minX + Self.inset, y: y, width: frame.width - 2 * Self.inset, height: Self.lineHeight))
            y += Self.lineHeight
        }
    }

    private func quiet(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: Self.factFont, .foregroundColor: TranscriptColors.quoteText])
    }

    private func draw(_ line: NSAttributedString?, in rect: NSRect) {
        line?.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    private func drawIcon(in slot: NSRect) {
        let configuration = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [TranscriptColors.quoteText]))
        guard let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else { return }

        icon.draw(
            in            : NSRect(
                x     : slot.midX - icon.size.width / 2,
                y     : slot.midY - icon.size.height / 2,
                width : icon.size.width,
                height: icon.size.height
            ),
            from          : .zero,
            operation     : .sourceOver,
            fraction      : 1,
            respectFlipped: true,
            hints         : nil
        )
    }
}
#endif
