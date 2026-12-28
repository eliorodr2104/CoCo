#if os(macOS)
import AppKit
import CodeEditTextView
import CoreText

/// Makes the rows of a line as it comes into sight, with each word in its colour.
///
/// The colours are nowhere else, least of all in the text: what is typed, what the reader finds later and another theme
/// are a matter of the lines in sight, however long the file is.
///
/// It also sets right two things of CodeEditTextView 0.12. In a line that takes several rows it gives every one after the
/// first more characters than it has room for: they were drawn past its end, clicks there missed, and what the search
/// found was marked in another place. And it adds and takes away the heights of lines until so much is lost to rounding
/// that the first line is no longer at the very top, where it looks for it: then no line was drawn at all. Nothing is lost
/// of whole numbers.
final class EditorRows: TextLayoutManagerRenderDelegate {

    /// What all of the text has.
    var attributes: [NSAttributedString.Key: Any] = [:]
    var colors    : [CodeToken.Kind: NSColor] = [:]
    /// How tall a row is, and more only where something in it is taller.
    var height    : CGFloat = 0
    /// Which words of a part of the text have a colour of their own.
    var tokens    : (NSRange) -> ArraySlice<CodeToken> = { _ in [] }
    /// How much is to be free under the line with these characters.
    var room      : (NSRange) -> CGFloat = { _ in 0 }
    /// Hears that a line has other rows now.
    var onLayout  : () -> Void = {}
    /// Whose rows they are.
    weak var layout: TextLayoutManager?

    /// The line that is being made.
    private let line = NSTextStorage()
    /// How much higher all above what is in sight turned out to be than it was taken for, but for what the text view itself
    /// scrolls by: that is `known`.
    private(set) var growth: CGFloat = 0
    private var known: CGFloat = 0

    func prepareForDisplay(
        textLine    : TextLine,
        displayData : TextLine.DisplayData,
        range       : NSRange,
        stringRef   : NSTextStorage,
        markedRanges: MarkedRanges?,
        attachments : [AnyTextAttachment]
    ) {
        line.beginEditing()
        line.setAttributedString(NSAttributedString(string: stringRef.mutableString.substring(with: range), attributes: attributes))
        for token in tokens(range) {
            guard let color = colors[token.kind], let part = token.range.intersection(range) else { continue }

            line.addAttribute(.foregroundColor, value: color, range: NSRange(location: part.location - range.location, length: part.length))
        }
        line.endEditing()
        textLine.prepareForDisplay(
            displayData : displayData,
            range       : NSRange(location: 0, length: range.length),
            stringRef   : line,
            markedRanges: markedRanges,
            attachments : []
        )
        defer { onLayout() }
        let rows = Array(textLine.lineFragments)
        textLine.lineFragments.removeAll()
        for row in rows {
            row.data.scaledHeight = max(height, (row.data.scaledHeight - 0.01).rounded(.up))
            if rows.count > 1, let text = Self.text(of: row.data) {
                row.data.width = CTLineGetOffsetForStringIndex(text, row.range.location + row.range.length, nil)
            }
            textLine.lineFragments.insert(
                line    : row.data,
                atOffset: row.range.location,
                length  : row.range.length,
                height  : row.data.scaledHeight
            )
        }
        guard range.length > 0, let layout, let place = layout.lineStorage.getLine(atOffset: range.location) else { return }

        let room = room(range)
        // The last row has the place for it, but is drawn as before. In a view without any width, as one is that was just
        // made, there is a row with nothing in it.
        if room > 0 { textLine.lineFragments.update(atOffset: textLine.lineFragments.length, delta: 0, deltaHeight: room) }

        // The lines are laid out from some way above what is in sight. The text view scrolls by what the first of them grows, as
        // far as that is drawn, but as the others do it lets what is in sight move.
        let top    = layout.delegate?.visibleRect.minY ?? 0
        let start  = place.yPos - known - growth
        let change = textLine.lineFragments.height - place.height
        if start < top - layout.verticalLayoutPadding {
            known  += change - room
            growth += room
        } else if start + place.height <= top, abs(change) > 0.01 {
            growth += change
        }
        // Whatever the line was before, it is as high as its rows are drawn after this, and what is added to it.
        if room > 0 { layout.lineStorage.update(atOffset: range.location, delta: 0, deltaHeight: room) }
    }

    /// What a line is taken to be before it is seen.
    func estimatedLineHeight() -> CGFloat? { height }

    func takeGrowth() -> CGFloat {
        defer { (growth, known) = (0, 0) }
        return growth
    }

    func lineFragmentView(for lineFragment: LineFragment) -> LineFragmentView {
        RowView()
    }

    /// Where a character is in its row. A place in the row is asked for, or, for what is to be marked, one in the line.
    // ponytail: in a second row longer than the first, the last few places are also the first few of the line's. They are
    // taken for the row's own, which the caret and the selection ask for.
    func characterXPosition(in lineFragment: LineFragment, for offset: Int) -> CGFloat {
        guard let text = Self.text(of: lineFragment) else { return lineFragment.width }

        let start = CTLineGetStringRange(text).location
        let place = offset > lineFragment.documentRange.length ? offset : start + offset
        return min(CTLineGetOffsetForStringIndex(text, place, nil), lineFragment.width)
    }

    /// Nothing but text is in a line here.
    private static func text(of row: LineFragment) -> CTLine? {
        guard case .text(let line) = row.contents.first?.data else { return nil }

        return line
    }

    /// Does not draw what belongs to the next row.
    private final class RowView: LineFragmentView {

        override func setLineFragment(
            _ newFragment: LineFragment,
            fragmentRange: NSRange,
            renderer     : LineFragmentRenderer
        ) {
            super.setLineFragment(newFragment, fragmentRange: fragmentRange, renderer: renderer)
            // The others may have a slanted letter that leans over the end.
            clipsToBounds = newFragment.contents.reduce(0) { $0 + $1.length } > fragmentRange.length
        }
    }
}
#endif
