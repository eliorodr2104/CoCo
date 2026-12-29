#if os(macOS)
import AppKit

/// A comment on some lines of a file, as a message shows it: where they are, and the first of them as they look there.
nonisolated extension RowPreparation {

    /// How many of the lines, of a comment that is alone in its message and of one among others.
    private static let commentedLines = (alone: 5, among: 2)

    static func commentExcerpt(
        on code  : String,
        at anchor: CodeAnchor,
        mark     : String?,
        isAlone  : Bool,
        width    : CGFloat,
        style    : TranscriptStyle
    ) -> NSAttributedString {
        let size  = style.quotePointSize
        let shown = shownLines(of: code, upTo: isAlone ? commentedLines.alone : commentedLines.among).joined(separator: "\n")
        let full  = commentPlace(anchor, named: anchor.shortPath, mark: mark, style: style)
        // In a narrow bubble the folder gives way first, then the middle of the name, and never the lines after it.
        let head  = full.size().width <= width ? full : commentPlace(anchor, named: anchor.name, mark: mark, style: style)
        head.addAttribute(
            .paragraphStyle,
            value: oneLine(.byTruncatingMiddle, gap: shown.isEmpty ? 0 : 4),
            range: NSRange(location: 0, length: head.length)
        )
        guard !shown.isEmpty else { return head }

        let lines = NSMutableAttributedString(
            string    : shown,
            attributes: [
                .font           : style.codeFont(ofSize: max(10, min(style.codePointSize, size) - 0.5)),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle : oneLine(.byTruncatingTail, gap: 1),
            ]
        )
        for token in CodeTokenizer.tokens(in: shown, language: anchor.fileExtension) where token.range.upperBound <= lines.length {
            lines.addAttribute(.foregroundColor, value: TranscriptColors.quotedSyntax(token.kind, in: style.theme), range: token.range)
        }
        head.append(NSAttributedString(string: "\n", attributes: head.attributes(at: head.length - 1, effectiveRange: nil)))
        head.append(lines)
        return head
    }

    private static func commentPlace(
        _ anchor  : CodeAnchor,
        named path: String,
        mark      : String?,
        style     : TranscriptStyle
    ) -> NSMutableAttributedString {
        let size  = style.quotePointSize
        let words = style.textFont(ofSize: size)
        let place = NSMutableAttributedString()
        if let icon = FileExtensionIcon.chipImage(forExtension: anchor.fileExtension, side: size, leading: 0) {
            let attachment = NSTextAttachment()
            attachment.image  = icon
            attachment.bounds = CGRect(origin: CGPoint(x: 0, y: ((words.capHeight - icon.size.height) / 2).rounded()), size: icon.size)
            place.append(NSAttributedString(attachment: attachment))
            place.append(NSAttributedString(string: " ", attributes: [.font: words]))
        }
        place.append(NSAttributedString(
            string    : path,
            attributes: [.font: style.textFont(ofSize: size, weight: .medium), .foregroundColor: NSColor.labelColor]
        ))
        let details = [anchor.span, anchor.isOutdated ? "outdated" : nil, mark.map { "#\($0)" }].compactMap(\.self)
        place.append(NSAttributedString(
            string    : details.map { "  \($0)" }.joined(),
            attributes: [
                .font           : NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        ))
        return place
    }

    /// The first lines there is something in, as far to the left as they go together. The last one says that there are more.
    static func shownLines(of code: String, upTo limit: Int) -> [String] {
        func isBlank(_ line: Substring) -> Bool { line.allSatisfy(\.isWhitespace) }

        let all    = code.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let some   = all.drop(while: isBlank)
        var shown  = some.prefix(limit)
        while let last = shown.last, isBlank(last) { shown.removeLast() }
        let indent = shown.filter { !isBlank($0) }.map { $0.prefix(while: \.isWhitespace) }.min { $0.count < $1.count } ?? ""
        var lines  = shown.map { line in
            (line.hasPrefix(indent) ? line.dropFirst(indent.count) : line).replacing("\t", with: "    ")
        }
        if some.dropFirst(limit).contains(where: { !isBlank($0) }) { lines[lines.count - 1] += " …" }
        return lines.map(String.init)
    }

    /// Whatever does not fit in the line is left out.
    private static func oneLine(_ mode: NSLineBreakMode, gap: CGFloat) -> NSParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode    = mode
        paragraph.paragraphSpacing = gap
        return paragraph
    }
}
#endif
