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
    var attributes: [NSAttributedString.Key: Any] = [:] { didSet { remake() } }
    var colors    : [CodeToken.Kind: NSColor] = [:] { didSet { remake() } }
    /// How tall a row is, and more only where something in it is taller.
    var height    : CGFloat = 0 { didSet { remake() } }
    /// Which words of a part of the text have a colour of their own.
    var tokens    : (NSRange) -> ArraySlice<CodeToken> = { _ in [] }
    /// How much is to be free under the line with these characters.
    var room      : (NSRange) -> CGFloat = { _ in 0 }
    /// Hears that a line has other rows now.
    var onLayout  : () -> Void = {}
    /// Whose rows they are.
    weak var layout: TextLayoutManager?
    /// How wide the widest row was that was made since this was last none.
    var widest    : CGFloat = 0

    /// The line that is being made.
    private let line = NSTextStorage()
    /// How much higher all above what is in sight turned out to be than it was taken for, but for what the text view itself
    /// scrolls by: that is `known`.
    private(set) var growth: CGFloat = 0
    private var known: CGFloat = 0
    /// The lines that have their rows with all the colours. One that is edited loses its rows.
    private var made: Set<TextLine.ID> = []

    func prepareForDisplay(
        textLine    : TextLine,
        displayData : TextLine.DisplayData,
        range       : NSRange,
        stringRef   : NSTextStorage,
        markedRanges: MarkedRanges?,
        attachments : [AnyTextAttachment]
    ) {
        // At each step of a resize all lines in sight are asked for again. Most are broken where they were: they keep their
        // rows, which are in their place then and drawn.
        let old  = markedRanges == nil && made.contains(textLine.id) ? Array(textLine.lineFragments) : []
        // One row that is not about to reach the end has nothing to break. The line only hears of its new width.
        let fits = old.count == 1 && old[0].range.length == range.length && old[0].data.width < displayData.maxWidth - 1
        if !fits { write(range, of: stringRef) }
        textLine.prepareForDisplay(
            displayData : displayData,
            range       : NSRange(location: 0, length: fits ? 0 : range.length),
            stringRef   : line,
            markedRanges: markedRanges,
            attachments : []
        )
        let new    = fits ? old : Array(textLine.lineFragments)
        let isSame = new.map(\.range) == old.map(\.range)
        let rows   = isSame ? old : new
        var isTold = !isSame
        defer { if isTold { onLayout() } }
        if markedRanges == nil { made.insert(textLine.id) } else { made.remove(textLine.id) }
        textLine.lineFragments.removeAll()
        for row in rows {
            defer { widest = max(widest, row.data.width) }
            if !isSame {
                row.data.scaledHeight = max(height, (row.data.scaledHeight - 0.01).rounded(.up))
                if rows.count > 1, let text = Self.text(of: row.data) {
                    row.data.width = CTLineGetOffsetForStringIndex(text, row.range.location + row.range.length, nil)
                }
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
        if room > 0 || abs(change) > 0.01 { isTold = true }
        if start < top - layout.verticalLayoutPadding {
            known  += change - room
            growth += room
        } else if start + place.height <= top, abs(change) > 0.01 {
            growth += change
        }
        // Whatever the line was before, it is as high as its rows are drawn after this, and what is added to it.
        if room > 0 { layout.lineStorage.update(atOffset: range.location, delta: 0, deltaHeight: room) }
    }

    /// Has every line made anew as it is laid out the next time.
    func remake() { made = [] }

    /// Takes on the characters of a line, each word in its colour.
    private func write(_ range: NSRange, of text: NSTextStorage) {
        line.beginEditing()
        line.setAttributedString(NSAttributedString(string: text.mutableString.substring(with: range), attributes: attributes))
        for token in tokens(range) {
            guard let color = colors[token.kind], let part = token.range.intersection(range) else { continue }

            line.addAttribute(.foregroundColor, value: color, range: NSRange(location: part.location - range.location, length: part.length))
        }
        line.endEditing()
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

    /// Does not draw what belongs to the next row, nor again what it shows already.
    private final class RowView: LineFragmentView {

        /// It was given the row it has.
        private var isSame = false

        /// The text view has a row drawn each time it puts it in its place.
        override var needsDisplay: Bool {
            get { super.needsDisplay }
            set {
                if isSame { isSame = false } else { super.needsDisplay = newValue }
            }
        }

        override func setLineFragment(
            _ newFragment: LineFragment,
            fragmentRange: NSRange,
            renderer     : LineFragmentRenderer
        ) {
            isSame = newFragment === lineFragment
            guard !isSame else { return }

            super.setLineFragment(newFragment, fragmentRange: fragmentRange, renderer: renderer)
            // The others may have a slanted letter that leans over the end.
            clipsToBounds = newFragment.contents.reduce(0) { $0 + $1.length } > fragmentRange.length
        }
    }
}
#endif
