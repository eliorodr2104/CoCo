#if os(macOS)
import AppKit

/// The changed lines of a file as `DiffTextView` is to show them: the words with their colours, each line hung from
/// its own start, and the room beside them for their numbers. Thousands of them take the text system several frames, so
/// that `laidOut` has another thread lay them out, which then hands over all of it and keeps nothing: the text system
/// may be used on any thread, but only by one at a time. The view made of it finds nothing left to lay out.
nonisolated struct DiffTextLayout {

    let document: DiffDocument
    let font    : NSFont
    let numbers : NSFont
    /// The room for the numbers, the margin before them included.
    let gutter  : CGFloat
    let text    : NSAttributedString
    /// The text system with all of the lines laid out, once another thread did that.
    private(set) var storage: NSTextStorage?

    /// More than are laid out well within a frame.
    static func isLong(_ document: DiffDocument) -> Bool {
        document.lines.last.map { NSMaxRange($0.range) > 12_000 } ?? false
    }

    @concurrent
    static func laidOut(
        _ document   : DiffDocument,
        family       : EditorFontFamily,
        pointSize    : CGFloat,
        usesLigatures: Bool = true,
        width        : CGFloat
    ) async -> sending DiffTextLayout {
        var layout    = DiffTextLayout(document, family: family, pointSize: pointSize, usesLigatures: usesLigatures)
        let storage   = NSTextStorage(attributedString: layout.text)
        let container = container(showing: storage)
        container.size.width = textWidth(in: width, beside: layout.gutter)
        // Else the main thread would go on with it by itself.
        container.layoutManager?.backgroundLayoutEnabled = false
        container.layoutManager?.ensureLayout(for: container)
        layout.storage = storage
        return layout
    }

    init(_ document: DiffDocument, family: EditorFontFamily, pointSize: CGFloat, usesLigatures: Bool = true) {
        self.document = document
        font          = family.nsFont(size: pointSize, usesLigatures: usesLigatures)
        numbers       = family.nsFont(size: pointSize - 1)
        let widest    = document.lines.compactMap(\.number).max() ?? 0
        gutter        = DiffTextView.margin + (NSString(string: "\(widest)").size(withAttributes: [.font: numbers]).width).rounded(.up) + DiffTextView.numberGap

        let gap    = Self.paragraph(DiffTextView.gapHeight)
        let column = " ".size(withAttributes: [.font: font]).width
        let whole  = document.text as NSString
        /// The lines' style, by how far in they start.
        var styles: [Int: NSParagraphStyle] = [:]
        let text = NSMutableAttributedString(string: document.text, attributes: [
            .font           : font,
            .foregroundColor: NSColor.labelColor,
            // The words in the middle of their line, which is taller than they are.
            .baselineOffset : ((DiffTextView.lineHeight - (font.ascender - font.descender)) / 2).rounded(.down),
        ])
        for shown in document.lines {
            if shown.kind == .hunk {
                text.addAttribute(.paragraphStyle, value: gap, range: NSRange(location: shown.range.location, length: 1))
                continue
            }
            let words = whole.rangeOfCharacter(from: Self.words, range: shown.range).location
            let start = words == NSNotFound ? 0 : min(words - shown.range.location, 24)
            let line  = styles[start] ?? Self.paragraph(DiffTextView.lineHeight, hanging: CGFloat(start + 2) * column)
            styles[start] = line
            text.addAttribute(.paragraphStyle, value: line, range: NSRange(location: shown.range.location, length: shown.range.length + 1))
            if shown.kind == .context {
                text.addAttribute(.foregroundColor, value: TranscriptColors.quoteText, range: shown.range)
            }
        }
        /// Looked up once each, and not for every one of thousands of words.
        var colors: [CodeToken.Kind: NSColor] = [:]
        let length = text.length
        for token in document.tokens where NSMaxRange(token.range) <= length {
            let color = colors[token.kind] ?? TranscriptColors.syntax(token.kind)
            colors[token.kind] = color
            text.addAttribute(.foregroundColor, value: color, range: token.range)
        }
        self.text = text
    }

    /// The text system that can say where each of its lines is without laying out all of them.
    static func container(showing storage: NSTextStorage) -> NSTextContainer {
        let manager   = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        manager.allowsNonContiguousLayout = true
        container.lineFragmentPadding     = 0
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        return container
    }

    /// The width of the lines in a view of `width`, from their numbers to the margin.
    static func textWidth(in width: CGFloat, beside gutter: CGFloat) -> CGFloat {
        max(40, width - gutter - DiffTextView.margin)
    }

    private static let words = CharacterSet.whitespaces.inverted

    /// What does not fit on a line goes on under its own first word, a little further in.
    private static func paragraph(_ height: CGFloat, hanging: CGFloat = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = height
        style.maximumLineHeight = height
        style.headIndent        = hanging
        return style
    }
}
#endif
