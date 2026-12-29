#if os(macOS)
import AppKit
import CodeEditTextView

/// The numbers of the lines beside the text. They go up and down with it, and stay where they are when it goes sideways.
/// A bar is before those there is something to say of, and the number under the pointer becomes a button to do that.
///
/// From left to right there are three lanes:
///
///     0 ..< 18                 kept for breakpoints. Only the thin bars are in it, at 6 ..< 9.
///     18 ..< width - 12        the numbers. The + is at their right end, and never left of 18.
///     width - 12 ..< width     nothing, up to the text.
final class LineNumbers: NSView {

    /// Breakpoints are to go here. Until then it takes no click, and the pointer in it brings no button.
    static let breakpointLane: Range<CGFloat> = 0..<18

    static let barPlace: CGFloat = 6
    static let barWidth: CGFloat = 3

    /// Before the numbers, and between them and the text.
    private static let margins: (before: CGFloat, after: CGFloat) = (breakpointLane.upperBound, 12)
    /// There is room for so many from the start, for the text to stay where it is as its tenth line comes.
    private static let digits = 3
    /// How far the button goes past the end of the number.
    private static let overhang: CGFloat = 3
    private static let morph: TimeInterval = 0.16

    /// The text's. Theirs is a little smaller, as in the chat.
    var codeFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    /// Without them there is still a place for the bars and the button.
    var showsNumbers = true
    /// What is behind them, where the text could be.
    var ground: NSColor?
    /// Behind the line with the caret, which `ground` covers.
    var currentLine: NSColor?
    /// The characters of the lines that have a bar.
    var bars: () -> [(range: NSRange, color: NSColor)] = { [] }

    /// Of the button, the line around it, and the + on it.
    var button: (fill: NSColor, edge: NSColor, ink: NSColor) = (.quaternaryLabelColor, .tertiaryLabelColor, .labelColor) {
        didSet { buttons.values.forEach { $0.paint(button) } }
    }
    var reducesMotion: () -> Bool = { MotionPreferences.reducesMotion }
    /// Whether something can be said of the lines.
    var takesComments: () -> Bool = { false }
    /// Hears of a click on the button, with the characters of its line.
    var onComment: (NSRange) -> Void = { _ in }

    private weak var textView: TextView?

    /// The line the pointer is beside.
    private var pointed: Int? {
        didSet {
            guard pointed != oldValue else { return }

            if let oldValue { hideButton(of: oldValue) }
            if let pointed { showButton(of: pointed) }
            toolTip = pointed == nil ? nil : "Comment on this line"
        }
    }

    /// Of the line the pointer is beside, and of those it has just left. Their numbers are not drawn with the others.
    private(set) var buttons: [Int: LineButton] = [:]

    init(_ textView: TextView) {
        self.textView = textView
        super.init(frame: .zero)
        wantsLayer = true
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
        let digit  = ("0" as NSString).size(withAttributes: [.font: font]).width
        let column = showsNumbers ? digit * CGFloat(max(String(count).count, Self.digits)) : LineButton.side - Self.overhang
        return (Self.margins.before + column + Self.margins.after).rounded(.up)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let textView, let layout = textView.layoutManager else { return }

        let part = dirtyRect.intersection(bounds)
        if let ground {
            ground.setFill()
            part.fill()
        }
        let font   = font
        let carets = carets
        for line in layout.linesStartingAt(max(part.minY, 0), until: part.maxY) {
            if ground != nil, let currentLine, carets.contains(line.index) {
                currentLine.setFill()
                CGRect(x: 0, y: line.yPos, width: bounds.width, height: line.height).intersection(part).fill(using: .sourceOver)
            }
            guard buttons[line.index] == nil, let (number, place) = number(of: line, in: font, carets: carets) else { continue }

            number.draw(at: place.origin)
        }
        for (range, color) in bars() where range.length > 0 {
            guard let first = layout.textLineForOffset(range.location), let last = layout.textLineForOffset(range.upperBound - 1) else { continue }

            color.setFill()
            CGRect(x: Self.barPlace, y: first.yPos, width: Self.barWidth, height: last.yPos + last.height - first.yPos).intersection(part).fill()
        }
    }

    private var font: NSFont { CodeLanguageStyle.gutterFont(codeFont) }

    /// The lines that have a caret, whose numbers are darker.
    private var carets: Set<Int> {
        guard let textView, let layout = textView.layoutManager else { return [] }

        return Set(textView.selectionManager.textSelections.compactMap { selection in
            selection.range.length == 0 ? layout.textLineForOffset(selection.range.location)?.index : nil
        })
    }

    private func number(
        of line: TextLineStorage<TextLine>.TextLinePosition,
        in font: NSFont,
        carets : Set<Int>
    ) -> (text: NSAttributedString, place: CGRect)? {
        guard showsNumbers, let row = line.data.lineFragments.first?.data else { return nil }

        let text = NSAttributedString(
            string    : "\(line.index + 1)",
            attributes: [
                .font           : font,
                .foregroundColor: carets.contains(line.index) ? NSColor.labelColor : .tertiaryLabelColor,
            ]
        )
        // On the line the code of the first row stands on. One without any has no room under that.
        let descent  = row.descent > 0 ? row.descent : -codeFont.descender
        let baseline = (row.height - descent + row.heightDifference / 2).rounded()
        let size     = text.size()
        return (text, CGRect(
            origin: CGPoint(x: bounds.maxX - Self.margins.after - size.width, y: line.yPos + baseline - font.ascender),
            size  : size
        ))
    }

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
        let isIn  = visibleRect.contains(point) && !Self.breakpointLane.contains(point.x)
        let line  = isIn && takesComments() ? textView?.layoutManager.textLineForPosition(max(point.y, 0)) : nil
        // Not beside what stands under the line.
        pointed = line.flatMap { point.y < max(CodeTextView.end(of: $0), $0.yPos + LineButton.side) ? $0.index : nil }
    }

    private var pointedLine: TextLineStorage<TextLine>.TextLinePosition? {
        pointed.flatMap { textView?.layoutManager.textLineForIndex($0) }
    }

    /// Where the button of a line is: in the middle of its first row, up to where the number ends.
    private func place(of line: TextLineStorage<TextLine>.TextLinePosition) -> CGRect {
        let height = line.data.lineFragments.first?.data.scaledHeight ?? line.height
        let side   = LineButton.side
        return CGRect(x: bounds.maxX - Self.margins.after - side + Self.overhang, y: line.yPos + (height - side) / 2, width: side, height: side)
    }

    /// They go along with their lines, which move as the text above them is edited.
    override func viewWillDraw() {
        super.viewWillDraw()
        guard !buttons.isEmpty else { return }

        let font = font, carets = carets
        for (index, button) in buttons {
            if let line = textView?.layoutManager.textLineForIndex(index) {
                button.place(place(of: line), number: number(of: line, in: font, carets: carets)?.place ?? .zero)
            } else {
                button.layer.removeFromSuperlayer()
                buttons[index] = nil
            }
        }
    }

    private func showButton(of index: Int) {
        guard let line = textView?.layoutManager.textLineForIndex(index) else { return }

        let button = buttons[index] ?? LineButton()
        if buttons[index] == nil {
            buttons[index] = button
            layer?.addSublayer(button.layer)
            redraw(line)
        }
        button.paint(self.button)
        write(line, on: button)
        button.show(over: reducesMotion() ? 0 : Self.morph)
    }

    private func hideButton(of index: Int) {
        guard let button = buttons[index] else { return }

        let layout = textView?.layoutManager
        // A caret may have come to the line meanwhile.
        if let line = layout?.textLineForIndex(index) { write(line, on: button) }
        button.hide(over: reducesMotion() ? 0 : Self.morph) { [weak self] in
            button.layer.removeFromSuperlayer()
            guard let self, buttons[index] === button else { return }

            buttons[index] = nil
            if let line = textView?.layoutManager.textLineForIndex(index) { redraw(line) }
        }
    }

    /// Has the number on it that is drawn there otherwise, for nobody to see one take the place of the other.
    private func write(_ line: TextLineStorage<TextLine>.TextLinePosition, on button: LineButton) {
        guard let (text, frame) = number(of: line, in: font, carets: carets) else { return button.write(nil) }

        button.place(place(of: line), number: frame)
        button.write(picture(of: text, in: frame.size))
    }

    /// Drawn at once: an image that draws itself later takes the colors of whatever appearance there is by then.
    private func picture(of text: NSAttributedString, in size: CGSize) -> CGImage? {
        let scale = window?.backingScaleFactor ?? 2
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide      : Int((size.width * scale).rounded(.up)),
            pixelsHigh      : Int((size.height * scale).rounded(.up)),
            bitsPerSample   : 8,
            samplesPerPixel : 4,
            hasAlpha        : true,
            isPlanar        : false,
            colorSpaceName  : .deviceRGB,
            bytesPerRow     : 0,
            bitsPerPixel    : 0
        ) else { return nil }

        bitmap.size = size
        effectiveAppearance.performAsCurrentDrawingAppearance {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            text.draw(at: .zero)
            NSGraphicsContext.restoreGraphicsState()
        }
        return bitmap.cgImage
    }

    private func redraw(_ line: TextLineStorage<TextLine>.TextLinePosition) {
        setNeedsDisplay(CGRect(x: 0, y: line.yPos, width: bounds.width, height: line.height))
    }
}
#endif
