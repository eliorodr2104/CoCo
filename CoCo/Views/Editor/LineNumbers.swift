#if os(macOS)
import AppKit
import CodeEditTextView

/// The numbers of the lines beside the text. They go up and down with it, and stay where they are when it goes sideways.
/// A bar is before those that somebody has to choose between.
final class LineNumbers: NSView {

    static let barPlace: CGFloat = 6
    static let barWidth: CGFloat = 3

    /// Before the numbers, and between them and the text.
    private static let margins: (before: CGFloat, after: CGFloat) = (18, 12)
    /// There is room for so many from the start, for the text to stay where it is as its tenth line comes.
    private static let digits = 3

    /// The text's. Theirs is a little smaller, as in the chat.
    var codeFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    /// What is behind them, where the text could be.
    var ground: NSColor?
    var barColor = NSColor.controlAccentColor
    /// The characters of the lines that have a bar.
    var barred: () -> [NSRange] = { [] }

    private weak var textView: TextView?

    init(_ textView: TextView) {
        self.textView = textView
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    /// What is beside the text is for the text.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func resetCursorRects() {
        addCursorRect(visibleRect.intersection(bounds), cursor: .arrow)
    }

    /// What they take up, with this many lines.
    func width(for count: Int) -> CGFloat {
        let digit = ("0" as NSString).size(withAttributes: [.font: font]).width
        return (Self.margins.before + digit * CGFloat(max(String(count).count, Self.digits)) + Self.margins.after).rounded(.up)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let textView, let layout = textView.layoutManager else { return }

        let part = dirtyRect.intersection(bounds)
        if let ground {
            ground.setFill()
            part.fill()
        }
        let font   = font
        let carets = Set(textView.selectionManager.textSelections.compactMap { selection in
            selection.range.length == 0 ? layout.textLineForOffset(selection.range.location)?.index : nil
        })
        for line in layout.linesStartingAt(max(part.minY, 0), until: part.maxY) {
            guard let row = line.data.lineFragments.first?.data else { continue }

            let number = NSAttributedString(
                string    : "\(line.index + 1)",
                attributes: [
                    .font           : font,
                    .foregroundColor: carets.contains(line.index) ? NSColor.labelColor : .tertiaryLabelColor,
                ]
            )
            // On the line the code of the first row stands on. One without any has no room under that.
            let descent  = row.descent > 0 ? row.descent : -codeFont.descender
            let baseline = (row.height - descent + row.heightDifference / 2).rounded()
            number.draw(at: CGPoint(
                x: bounds.maxX - Self.margins.after - number.size().width,
                y: line.yPos + baseline - font.ascender
            ))
        }
        barColor.setFill()
        for range in barred() where range.length > 0 {
            guard let first = layout.textLineForOffset(range.location), let last = layout.textLineForOffset(range.upperBound - 1) else { continue }

            CGRect(x: Self.barPlace, y: first.yPos, width: Self.barWidth, height: last.yPos + last.height - first.yPos).intersection(part).fill()
        }
    }

    private var font: NSFont { CodeLanguageStyle.gutterFont(codeFont) }
}
#endif
