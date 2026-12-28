#if os(macOS)
import AppKit
import CodeEditTextView

/// The numbers of the lines beside the text. They go up and down with it, and stay where they are when it goes sideways.
/// A bar is before those there is something to say of, and in the place of the one under the pointer a button to do that.
final class LineNumbers: NSView {

    static let barPlace: CGFloat = 6
    static let barWidth: CGFloat = 3

    /// Before the numbers, and between them and the text.
    private static let margins: (before: CGFloat, after: CGFloat) = (18, 12)
    /// There is room for so many from the start, for the text to stay where it is as its tenth line comes.
    private static let digits = 3
    private static let buttonSide: CGFloat = 17

    /// The text's. Theirs is a little smaller, as in the chat.
    var codeFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    /// What is behind them, where the text could be.
    var ground: NSColor?
    /// The characters of the lines that have a bar.
    var bars: () -> [(range: NSRange, color: NSColor)] = { [] }

    /// Of the button, and of the + on it.
    var button: (fill: NSColor, ink: NSColor) = (.controlAccentColor, .white)
    /// Whether something can be said of the lines.
    var takesComments: () -> Bool = { false }
    /// Hears of a click on the button, with the characters of its line.
    var onComment: (NSRange) -> Void = { _ in }

    private weak var textView: TextView?

    /// The line the pointer is beside.
    private var pointed: Int? {
        didSet {
            guard pointed != oldValue else { return }

            needsDisplay = true
            toolTip      = pointed == nil ? nil : "Comment on this line"
        }
    }

    init(_ textView: TextView) {
        self.textView = textView
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    /// What is beside the text is for the text, but for the button.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview, pointedLine.map(place)?.contains(convert(point, from: superview)) == true else { return nil }

        return self
    }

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
            guard line.index != pointed else {
                drawButton(in: place(of: line))
                continue
            }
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
        for (range, color) in bars() where range.length > 0 {
            guard let first = layout.textLineForOffset(range.location), let last = layout.textLineForOffset(range.upperBound - 1) else { continue }

            color.setFill()
            CGRect(x: Self.barPlace, y: first.yPos, width: Self.barWidth, height: last.yPos + last.height - first.yPos).intersection(part).fill()
        }
    }

    private var font: NSFont { CodeLanguageStyle.gutterFont(codeFont) }

    // MARK: The button

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if trackingAreas.isEmpty {
            addTrackingArea(NSTrackingArea(
                rect   : .zero,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeInActiveApp, .inVisibleRect],
                owner  : self
            ))
        }
        // The lines went by under a pointer that rests.
        if pointed != nil, let window { point(at: window.mouseLocationOutsideOfEventStream) }
    }

    override func mouseEntered(with event: NSEvent) { point(at: event.locationInWindow) }

    override func mouseMoved(with event: NSEvent) { point(at: event.locationInWindow) }

    override func mouseExited(with event: NSEvent) { pointed = nil }

    /// It is not for whoever is behind.
    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        guard let line = pointedLine, place(of: line).contains(convert(event.locationInWindow, from: nil)) else { return }

        onComment(line.range)
    }

    private func point(at location: CGPoint) {
        let point = convert(location, from: nil)
        let line  = visibleRect.contains(point) && takesComments() ? textView?.layoutManager.textLineForPosition(max(point.y, 0)) : nil
        // Not beside what stands under the line.
        pointed = line.flatMap { point.y < max(CodeTextView.end(of: $0), $0.yPos + Self.buttonSide) ? $0.index : nil }
    }

    private var pointedLine: TextLineStorage<TextLine>.TextLinePosition? {
        pointed.flatMap { textView?.layoutManager.textLineForIndex($0) }
    }

    /// Where the button of a line is: in the middle of its first row, up to where the number ends.
    private func place(of line: TextLineStorage<TextLine>.TextLinePosition) -> CGRect {
        let height = line.data.lineFragments.first?.data.scaledHeight ?? line.height
        let side   = Self.buttonSide
        return CGRect(x: bounds.maxX - Self.margins.after - side + 3, y: line.yPos + (height - side) / 2, width: side, height: side)
    }

    private func drawButton(in place: CGRect) {
        button.fill.setFill()
        NSBezierPath(cgPath: CoCoRadii.path(place, radius: CoCoRadii.mini - 1)).fill()
        button.ink.setFill()
        for size in [CGSize(width: 9, height: 1.5), CGSize(width: 1.5, height: 9)] {
            let bar = CGRect(x: place.midX - size.width / 2, y: place.midY - size.height / 2, width: size.width, height: size.height)
            NSBezierPath(roundedRect: bar, xRadius: 0.75, yRadius: 0.75).fill()
        }
    }
}
#endif
