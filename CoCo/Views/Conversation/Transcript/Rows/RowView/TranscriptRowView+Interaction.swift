#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Selection and action

    override func mouseDown(with event: NSEvent) {
        if onPress?(event.clickCount) == true { return }

        let point = convert(event.locationInWindow, from: nil)
        if let row, let block = copyControl(at: point, in: row) {
            onAction?(.copyBlock(index: block))
            return
        }
        // A quote goes to its message; the press first takes the keyboard, as on any row.
        if let index = row?.geometry.quotes.firstIndex(where: { $0.band.contains(point) }) {
            onPointer?(.press, event.locationInWindow)
            onAction?(.openQuote(index: index))
            return
        }
        guard let row, blockCharacter(at: point, boundary: true) != nil || row.geometry.surface.contains(point)
        else {
            super.mouseDown(with: event)
            return
        }
        // The summary opens and folds the line however quickly it is clicked, and so does what is empty under it.
        if Self.lineFrame(of: row)?.contains(point) == true || isEmpty(at: point, in: row) {
            // A press first, as on any row, so the keyboard comes here and no outline is drawn.
            onPointer?(.press, event.locationInWindow)
            onActivate?()
            return
        }
        pressLocation = event.locationInWindow
        didDrag       = false
        onPointer?(.press, event.locationInWindow)
    }

    /// Past the viewport's edge the drag scrolls it; the controller keeps the
    /// selection's far end on whichever row is then under the pointer.
    override func mouseDragged(with event: NSEvent) {
        guard let press = pressLocation else { return }
        if !didDrag, hypot(event.locationInWindow.x - press.x, event.locationInWindow.y - press.y) > 2 {
            didDrag = true
            onPointer?(.dragStart, press)
        }
        guard didDrag else { return }
        autoscroll(with: event)
        onPointer?(.drag, event.locationInWindow)
    }

    /// A click that did not drag opens the link under it, as its explicit
    /// action, or else selects the bubble.
    override func mouseUp(with event: NSEvent) {
        defer { pressLocation = nil }
        guard !didDrag, pressLocation != nil, row != nil else { return }
        if let link = link(at: convert(event.locationInWindow, from: nil)) {
            onAction?(link)
            return
        }
        // On the release, as the words of a step can be selected with a drag.
        let point = convert(event.locationInWindow, from: nil)
        if let step = planStep(at: point) {
            onAction?(.togglePlanStep(index: step))
            return
        }
        // Outside a message, which is selected whole from anywhere on it, only a double click on words selects.
        let count = row?.item.messageID != nil || isOnWords(point) ? event.clickCount : 1
        onPointer?(.click(count: count, modifiers: event.modifierFlags), event.locationInWindow)
    }

    /// Whether `point` is on nothing in an open tool line: no words, no link, no commit and no box.
    private func isEmpty(at point: CGPoint, in row: PreparedRow) -> Bool {
        guard row.item.disclosure == true, !isOnWords(point), link(at: point) == nil, commit(at: point) == nil else { return false }

        return !row.text.blocks.indices.contains { index in
            switch row.text.blocks[index].kind {
            case .toolCommand, .toolHeader: Self.box(at: index, of: row).contains(point)
            default:                        false
            }
        }
    }

    /// Whether `point` is on a line of words as they are laid out, and not beside or between them.
    func isOnWords(_ point: CGPoint) -> Bool {
        stacks.indices.contains { block in
            guard let (_, manager, container) = stacks[block], textWindow(of: block).contains(point) else { return false }

            let frame = textFrame(of: block)
            let place = CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
            let glyph = manager.glyphIndex(for: place, in: container)
            guard glyph < manager.numberOfGlyphs else { return false }

            return manager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).insetBy(dx: -2, dy: 0).contains(place)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let hit = blockCharacter(at: convert(event.locationInWindow, from: nil))
        return onMenu?(hit?.block, hit.map { ranges[$0.block].location + $0.offset })
    }

    override func accessibilityPerformPress() -> Bool {
        guard row?.item.disclosure != nil else { return false }
        onActivate?()
        return true
    }

    /// Worded when assistive technology asks, never on configure: a tool line's
    /// label reads every step's JSON, and a resize configures each visible row per frame.
    override func accessibilityLabel() -> String? {
        guard let row else { return nil }
        return TranscriptWording.accessibilityLabel(
            for          : row.item,
            assistantName: assistantName,
            content      : row.item.messageID != nil ? PreparedText.plain(row.text.string) : nil,
            showsTime    : row.item.endsGroup && style.showsTimes
        )
    }

    private func copyControl(at point: CGPoint, in row: PreparedRow) -> Int? {
        row.text.blocks.indices.first { index in
            row.text.blocks[index].isCopyable && row.geometry.blocks.indices.contains(index)
                && RowGeometry.copyControl(in: row.geometry.blocks[index], kind: row.text.blocks[index].kind)
                    .insetBy(dx: -4, dy: -4).contains(point)
        }
    }

    /// The character boundary in the row's text nearest `point`, anywhere in
    /// the row: above its text is the start, below it the end, and between
    /// two blocks the start of the lower one.
    func nearestCharacter(to point: CGPoint) -> Int {
        guard let row else { return 0 }
        let texts = row.geometry.blocks.indices.filter { stacks.indices.contains($0) && stacks[$0] != nil }
        guard let block = texts.first(where: { point.y < row.geometry.blocks[$0].maxY }) else {
            return row.length
        }
        guard point.y >= row.geometry.blocks[block].minY, let (storage, manager, container) = stacks[block] else {
            return ranges[block].location
        }
        let frame = textFrame(of: block)
        var fraction: CGFloat = 0
        let index = manager.characterIndex(
            for                                : CGPoint(x: point.x - frame.minX, y: point.y - frame.minY),
            in                                 : container,
            fractionOfDistanceBetweenInsertionPoints: &fraction
        )
        return ranges[block].location + min(storage.length, index + (fraction > 0.5 ? 1 : 0))
    }

    /// The block under `point` and the character in it: the character hit,
    /// or with `boundary` the nearest insertion point.
    private func blockCharacter(at point: CGPoint, boundary: Bool = false) -> (block: Int, offset: Int)? {
        guard let row else { return nil }
        let frames = row.geometry.blocks
        guard let block = frames.indices.first(where: {
            stacks.indices.contains($0) && stacks[$0] != nil && frames[$0].insetBy(dx: -4, dy: -4).contains(point)
        }), let (storage, manager, container) = stacks[block] else { return nil }
        let frame = textFrame(of: block)
        var fraction: CGFloat = 0
        let index = manager.characterIndex(
            for                                : CGPoint(x: point.x - frame.minX, y: point.y - frame.minY),
            in                                 : container,
            fractionOfDistanceBetweenInsertionPoints: &fraction
        )
        return (block, min(storage.length, index + (boundary && fraction > 0.5 ? 1 : 0)))
    }

    /// A tool line or an answered request's, as wide as the column: where it opens and folds, and what the
    /// hover lights.
    static func lineFrame(of row: PreparedRow) -> CGRect? {
        guard row.item.disclosure != nil, var line = row.geometry.blocks.first else { return nil }

        line.size.width = row.geometry.surface.width
        return line
    }

    /// Where a box comes off as soon as it is dragged: its header.
    var headers: [CGRect] {
        guard let row else { return [] }

        return zip(row.text.blocks, row.geometry.blocks).compactMap { block, frame in
            if case .toolHeader = block.kind { return ToolLineMetrics.box(in: frame) }
            guard block.isCompleteCode else { return nil }

            return CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: CodeLanguageStyle.headerHeight)
        }
    }

    override func resetCursorRects() {
        if let row, let line = Self.lineFrame(of: row) { addCursorRect(line, cursor: .pointingHand) }
        for link in links {
            for frame in link.frames { addCursorRect(frame, cursor: .pointingHand) }
        }
        // The header of a box takes it along; the words under it are there to be selected.
        for box in headers { addCursorRect(box, cursor: .openHand) }
        if let row, case .plan(let steps, _, _) = row.item.kind {
            for title in steps.indices.compactMap({ planTitle($0, of: row) }) { addCursorRect(title, cursor: .pointingHand) }
        }
        for quote in row?.geometry.quotes ?? [] { addCursorRect(quote.band, cursor: .pointingHand) }
    }

    // MARK: Hover

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard hoverArea == nil else { return }
        let area = NSTrackingArea(
            rect   : .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner  : self
        )
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        isHoveringLine = row.flatMap(Self.lineFrame(of:))?.contains(point) ?? false
        hover(over: link(at: point))
        litCommit = commit(at: point)
        hoveredPlanStep = planStep(at: point)
        isHoveringRow = true
    }

    override func mouseExited(with event: NSEvent) {
        isHoveringLine = false
        hover(over: nil)
        litCommit = nil
        hoveredPlanStep = nil
        isHoveringRow = false
    }
}
#endif
