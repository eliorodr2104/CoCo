#if os(macOS)
import AppKit

/// The changed lines of a file as one text to read, select and take pieces from. The numbers, the grounds of what
/// changed and what stands for the lines left out are drawn beside and under the words, and are not among them.
final class DiffTextView: NSTextView {

    static let lineHeight: CGFloat = 21
    static let margin    : CGFloat = 20
    private static let gapHeight : CGFloat = 38
    private static let numberGap : CGFloat = 16

    private(set) var document: DiffDocument?
    private var codeFont   = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    private var numbers  = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    private(set) var gutter: CGFloat = 0
    /// Where a drag along the numbers began.
    private var pressedLine: Int?

    /// Told once some of the text is to go into the message being written.
    var onTake: ((MessageQuote, _ area: CGRect) -> Void)?

    /// Told what scrolls the text whenever that is something else, or nothing.
    var onEnclosed: ((NSClipView?) -> Void)?

    // The review, which `DiffTextView+Review` shows.
    weak var changes : GitChangesViewModel?
    var accent       = NSColor.controlAccentColor {
        didSet { if accent != oldValue { noteViews.values.forEach { $0.accent = accent } } }
    }
    /// Hunks reviewed, by their place among all.
    var reviewed     : Set<Int> = []
    var toggles      : [Int: HunkToggle] = [:]
    var noteViews    : [DiffNote.ID: DiffNoteView] = [:]
    /// The note under each line that has one, and the room it takes there.
    var noteLines    : [Int: DiffNote.ID] = [:]
    var noteHeights  : [Int: CGFloat] = [:]
    /// One just begun, which gets the keyboard once it is there.
    var noteToWrite  : DiffNote.ID?
    var awaitsPlacing = false
    /// What was in sight when the review was last put in its place; nil once that no longer says where it goes.
    var placed       : Sight?

    /// All that a scroll changes of where the review goes.
    struct Sight: Equatable {

        /// The first and last line, or nil with none.
        let lines     : ClosedRange<Int>?
        let hasToggles: Bool
    }

    /// The hunk under the pointer, and the line.
    private var hovered: Range<Int>? { didSet { if hovered != oldValue { placePill() } } }
    private(set) var hoveredLine: Int? { didSet { if hoveredLine != oldValue { placePill() } } }
    private var tracking: NSTrackingArea?
    /// Whether there is a piece to take of some of the text, kept while it is the same text: what scrolls asks at
    /// every step, and making the piece goes through all of its lines.
    private var taking: (range: NSRange, isWhole: Bool, isThere: Bool)?
    /// How many pieces were made of the text, each of which goes through all of its lines.
    private(set) var pieceCount = 0

    private lazy var pill     = makePill(RowAction.addPiece(block: 0).symbolName, "Put these lines in your message", #selector(takePiece))
    private lazy var notePill = makePill("plus.bubble", "Write a note here", #selector(writeNote))

    private func makePill(_ symbol: String, _ help: String, _ action: Selector) -> ActionPill {
        let pill = ActionPill(frame: .zero)
        pill.symbolName = symbol
        pill.symbolSize = 11
        pill.showsTitle = false
        pill.toolTip    = help
        pill.target     = self
        pill.action     = action
        pill.isHidden   = true
        addSubview(pill)
        return pill
    }

    static func make() -> DiffTextView {
        // The text system that can say where each of its lines is without laying out all of them.
        let storage   = NSTextStorage()
        let manager   = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        manager.allowsNonContiguousLayout = true
        container.lineFragmentPadding     = 0
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)

        let view = DiffTextView(frame: .zero, textContainer: container)
        manager.delegate             = view
        view.isEditable              = false
        view.isSelectable            = true
        view.isRichText              = false
        view.drawsBackground         = false
        view.isVerticallyResizable   = true
        view.isHorizontallyResizable = false
        view.autoresizingMask        = [.width]
        view.textContainerInset      = NSSize(width: 0, height: 4)
        view.minSize                 = .zero
        view.maxSize                 = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        // What was added or removed still shows through, and the words keep their colours.
        view.selectedTextAttributes  = [.backgroundColor: NSColor.selectedTextBackgroundColor.withAlphaComponent(0.55)]
        view.setAccessibilityLabel("Changed lines")
        return view
    }

    // MARK: Content

    /// Another file starts at its top; the same one, changed, stays where the reader is.
    func show(_ document: DiffDocument, family: EditorFontFamily, pointSize: CGFloat) {
        let font = family.nsFont(size: pointSize)
        guard document != self.document || font != codeFont else { return }

        let isOther = document.path != self.document?.path
        self.document = document
        taking    = nil
        codeFont  = font
        numbers = family.nsFont(size: pointSize - 1)
        let widest = document.lines.compactMap(\.number).max() ?? 0
        gutter  = Self.margin + (NSString(string: "\(widest)").size(withAttributes: [.font: numbers]).width).rounded(.up) + Self.numberGap

        let gap    = Self.paragraph(Self.gapHeight)
        let column = " ".size(withAttributes: [.font: font]).width
        let whole  = document.text as NSString
        /// The lines' style, by how far in they start.
        var styles: [Int: NSParagraphStyle] = [:]
        let text = NSMutableAttributedString(string: document.text, attributes: [
            .font           : font,
            .foregroundColor: NSColor.labelColor,
            // The words in the middle of their line, which is taller than they are.
            .baselineOffset : ((Self.lineHeight - (font.ascender - font.descender)) / 2).rounded(.down),
        ])
        for shown in document.lines {
            if shown.kind == .hunk {
                text.addAttribute(.paragraphStyle, value: gap, range: NSRange(location: shown.range.location, length: 1))
                continue
            }
            let words = whole.rangeOfCharacter(from: Self.words, range: shown.range).location
            let start = words == NSNotFound ? 0 : min(words - shown.range.location, 24)
            let line  = styles[start] ?? Self.paragraph(Self.lineHeight, hanging: CGFloat(start + 2) * column)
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
        hovered     = nil
        hoveredLine = nil
        // All of it is put back on the new lines.
        reviewed    = []
        noteHeights = [:]
        noteLines   = [:]
        textStorage?.setAttributedString(text)
        setSelectedRange(NSRange(location: 0, length: 0))
        fit()
        placed = nil
        // Not what it is only a part of.
        if isOther, enclosingScrollView?.documentView === self { scroll(.zero) }
        needsDisplay = true
        placePill()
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

    /// How high all of the lines are at that width.
    func height(forWidth width: CGFloat) -> CGFloat {
        if frame.width != width { setFrameSize(NSSize(width: width, height: frame.height)) }
        guard let layoutManager, let textContainer, layoutManager.numberOfGlyphs > 0 else { return 0 }

        layoutManager.ensureLayout(for: textContainer)
        return (layoutManager.lineFragmentRect(forGlyphAt: layoutManager.numberOfGlyphs - 1, effectiveRange: nil).maxY + 2 * textContainerInset.height).rounded(.up)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onEnclosed?(window == nil ? nil : enclosingScrollView?.contentView)
    }

    override var textContainerOrigin: NSPoint {
        NSPoint(x: gutter, y: textContainerInset.height)
    }

    /// SwiftUI gives it its width. If it also grew with the view around it, a file would be laid out twice as it opens.
    override func resize(withOldSuperviewSize oldSize: NSSize) {
        if enclosingScrollView?.documentView === self { super.resize(withOldSuperviewSize: oldSize) }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let isWider = newSize.width != frame.width
        super.setFrameSize(newSize)
        fit()
        placePill()
        isWider ? fitNotes() : placeReview()
    }

    private func fit() {
        let width = max(40, bounds.width - gutter - Self.margin)
        if textContainer?.size.width != width {
            textContainer?.size = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        }
    }

    // MARK: Where things are

    /// Where a line is from edge to edge, all the rows it takes, without the note under it.
    func frame(ofLine index: Int) -> CGRect? {
        guard let document, let layoutManager, document.lines.indices.contains(index) else { return nil }

        let range  = document.lines[index].range
        // With its end, so that one with no words has a place too.
        let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(location: range.location, length: range.length + 1), actualCharacterRange: nil)
        guard glyphs.length > 0 else { return nil }

        let first = layoutManager.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
        let last  = layoutManager.lineFragmentRect(forGlyphAt: NSMaxRange(glyphs) - 1, effectiveRange: nil)
        return CGRect(x: 0, y: first.minY + textContainerOrigin.y, width: bounds.width, height: last.maxY - first.minY - (noteHeights[index] ?? 0))
    }

    func line(at point: CGPoint) -> Int? {
        guard let document, let layoutManager, let textContainer, !document.lines.isEmpty else { return nil }

        let inText = CGPoint(x: 0, y: point.y - textContainerOrigin.y)
        return document.line(at: layoutManager.characterIndexForGlyph(at: layoutManager.glyphIndex(for: inText, in: textContainer)))
    }

    private func area(of lines: Range<Int>) -> CGRect? {
        guard let first = frame(ofLine: lines.lowerBound), let last = frame(ofLine: lines.upperBound - 1) else { return nil }

        return first.union(last)
    }

    /// The lines the selection has words of.
    var selectedLines: Range<Int>? {
        let range = selectedRange()
        guard range.length > 0, let document, let first = document.line(at: range.location),
              let last = document.line(at: NSMaxRange(range) - 1), first <= last else { return nil }

        return first ..< last + 1
    }

    // MARK: Drawing

    /// What is to be drawn: the text view hands all of itself to `drawBackground`.
    private var asked = NSRect.null

    override func draw(_ dirtyRect: NSRect) {
        asked = dirtyRect
        defer { asked = .null }
        super.draw(dirtyRect)
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        let rect = asked.isNull ? rect : rect.intersection(asked)
        guard let document, let first = line(at: rect.origin) else { return }

        let added   = TranscriptColors.added
        let removed = TranscriptColors.alert
        let quiet   = reviewed.reduce(into: IndexSet()) { set, hunk in
            if document.hunks.indices.contains(hunk) { set.insert(integersIn: document.hunks[hunk]) }
        }
        for index in first ..< document.lines.count {
            guard let frame = frame(ofLine: index), frame.minY < rect.maxY else { return }

            let line = document.lines[index]
            var ink  = NSColor.secondaryLabelColor
            switch line.kind {
            case .addition: ink = added
            case .deletion: ink = removed
            case .context : break
            case .hunk:
                let label = NSAttributedString(string: line.label, attributes: [
                    .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
                ])
                label.draw(
                    with   : CGRect(x: gutter, y: frame.midY - 7, width: bounds.width - gutter - Self.margin - toggleRoom, height: 15),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
                )
                continue
            }
            if line.kind != .context {
                NSGradient(starting: ink.withAlphaComponent(quiet.contains(index) ? 0.07 : 0.15), ending: ink.withAlphaComponent(0.03))?.draw(in: frame, angle: 0)
            }
            if let number = line.number {
                let words = NSAttributedString(string: "\(number)", attributes: [.font: numbers, .foregroundColor: ink])
                let size  = words.size()
                words.draw(at: CGPoint(x: gutter - Self.numberGap - size.width, y: frame.minY + (Self.lineHeight - size.height) / 2))
            }
        }
    }

    // MARK: Pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard tracking == nil else { return }

        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let line = line(at: convert(event.locationInWindow, from: nil))
        hovered     = line.flatMap { document?.hunk(around: $0) }
        hoveredLine = hovered == nil ? nil : line
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        // The button at its end is over the text, and the pointer goes there.
        if !visibleRect.contains(convert(event.locationInWindow, from: nil)) {
            hovered     = nil
            hoveredLine = nil
        }
    }

    /// Whether the selected words are at `point`, from where they can be taken.
    func isOnSelection(_ point: CGPoint) -> Bool {
        guard selectedRange().length > 0, let layoutManager, let textContainer else { return false }

        let inText = CGPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph  = layoutManager.glyphIndex(for: inText, in: textContainer)
        return layoutManager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).insetBy(dx: -4, dy: 0).contains(inText)
            && NSLocationInRange(layoutManager.characterIndexForGlyph(at: glyph), selectedRange())
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if point.x < gutter - Self.numberGap / 2, let line = line(at: point) {
            // Along the numbers whole lines are selected.
            window?.makeFirstResponder(self)
            pressedLine = line
            selectLines(to: line)
        } else if event.clickCount == 1, isOnSelection(point) {
            // It may be taken from here: the text system would begin another selection at once.
            pressedLine = nil
        } else {
            pressedLine = nil
            super.mouseDown(with: event)
            placePill()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard pressedLine != nil else { return }

        autoscroll(with: event)
        if let line = line(at: convert(event.locationInWindow, from: nil)) { selectLines(to: line) }
    }

    override func mouseUp(with event: NSEvent) {
        defer { pressedLine = nil }
        guard pressedLine == nil, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }

        // A click on the selection, and nothing was taken.
        setSelectedRange(NSRange(location: selectedRange().location, length: 0))
        placePill()
    }

    private func selectLines(to line: Int) {
        guard let document, let start = pressedLine else { return }

        setSelectedRange(document.range(of: min(start, line) ..< max(start, line) + 1))
        placePill()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(CGRect(x: 0, y: visibleRect.minY, width: gutter - Self.numberGap / 2, height: visibleRect.height), cursor: .arrow)
    }

    // MARK: Pieces

    /// What there is to take: the selection, or else the hunk under the pointer.
    private var offer: (lines: Range<Int>, range: NSRange, isWhole: Bool)? {
        if let lines = selectedLines { return (lines, selectedRange(), false) }

        return hovered.flatMap { hunk in document.map { (hunk, $0.range(of: hunk), true) } }
    }

    private func piece(of range: NSRange, isWhole: Bool) -> MessageQuote? {
        pieceCount += 1
        return document?.piece(of: range, isWhole: isWhole)
    }

    /// What there is to take and where it is. Made when it is taken; `offeredArea` is for all else.
    private var offered: (piece: MessageQuote, area: CGRect)? {
        guard let offer, let piece = piece(of: offer.range, isWhole: offer.isWhole), let area = area(of: offer.lines) else { return nil }

        return (piece, area)
    }

    private var offeredArea: CGRect? {
        guard let offer else { return nil }

        if taking?.range != offer.range || taking?.isWhole != offer.isWhole {
            taking = (offer.range, offer.isWhole, piece(of: offer.range, isWhole: offer.isWhole) != nil)
        }
        return taking?.isThere == true ? area(of: offer.lines) : nil
    }

    /// The selection as something to carry, for whoever has the pointer on it.
    var selectedPiece: (piece: MessageQuote, area: CGRect)? {
        selectedLines == nil ? nil : offered
    }

    /// In the margin, beside the first line in sight of what it takes: it never covers any of it.
    func placePill() {
        place(pill, x: 1, y: offeredArea.map { min(max($0.minY, visibleRect.minY), $0.maxY - Self.lineHeight) })
        // In the other margin, beside the last of the lines it would be about.
        place(notePill, x: bounds.width - Self.margin, y: linesToNote.flatMap { frame(ofLine: $0.upperBound - 1)?.minY })
    }

    private func place(_ pill: ActionPill, x: CGFloat, y: CGFloat?) {
        guard let y, y < visibleRect.maxY, y + Self.lineHeight > visibleRect.minY else {
            pill.isHidden = true
            return
        }

        pill.frame = CGRect(x: x, y: y + 1, width: Self.margin - 1, height: Self.lineHeight - 2)
        guard pill.isHidden else { return }

        pill.isHidden = false
        if !MotionPreferences.reducesMotion {
            let fade = CATransition()
            fade.type     = .fade
            fade.duration = 0.12
            pill.layer?.add(fade, forKey: kCATransition)
        }
    }

    @objc private func takePiece() {
        guard let (piece, area) = offered else { return }

        pill.isHidden = true
        onTake?(piece, area.intersection(visibleRect))
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        hovered   = line(at: point).flatMap { document?.hunk(around: $0) }
        hoveredLine = hovered == nil ? nil : line(at: point)
        let menu  = NSMenu()
        if let hovered, selectedLines == nil, let document { setSelectedRange(document.range(of: hovered)) }
        guard selectedLines != nil else { return nil }

        menu.addItem(withTitle: "Add to Message", action: #selector(takePiece), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Write a Note", action: #selector(writeNote), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Copy", action: #selector(copy(_:)), keyEquivalent: "").target = self
        return menu
    }

    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        guard selectedLines != nil else { return nil }

        return [
            NSAccessibilityCustomAction(name: "Add selection to message") { [weak self] in
                self?.takePiece()
                return true
            },
            NSAccessibilityCustomAction(name: "Write a note on the selection") { [weak self] in
                self?.writeNote()
                return true
            },
        ]
    }

    /// The code alone, whatever stands between its lines.
    override func writeSelection(to pasteboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        guard let document, let lines = selectedLines else { return false }

        let whole = document.text as NSString
        let words = document.lines[lines].filter { $0.kind != .hunk }
            .map { whole.substring(with: NSIntersectionRange($0.range, selectedRange())) }
            .joined(separator: "\n")
        pasteboard.declareTypes([.string], owner: nil)
        return pasteboard.setString(words, forType: .string)
    }
}
#endif
