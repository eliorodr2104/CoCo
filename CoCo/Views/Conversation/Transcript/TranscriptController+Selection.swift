#if os(macOS)
import AppKit
import Observation

extension TranscriptController {

    // MARK: Selection

    /// The part of the row at `index` the selection covers, as its view draws it.
    func selectedRange(ofRow index: Int) -> NSRange? {
        guard let selection = textSelection, !selection.isEmpty else { return nil }
        return selection.span(in: rows)?.range(ofRow: index, in: rows)
    }

    /// Replaces the text selection and redraws the rows on screen. A text
    /// selection replaces any bubble selection.
    func select(_ selection: TranscriptSelection?) {
        textSelection = selection
        if selection?.isEmpty == false, !bubbleSelection.isEmpty { bubbleSelection = []; bubbleBase = [] }
        showSelection()
    }

    /// Gives every live cell its part of the selection, so a row the recycler
    /// brings back draws what the logical selection says and nothing older.
    func showSelection() {
        for indexPath in collectionView.indexPathsForVisibleItems() where rows.indices.contains(indexPath.item) {
            guard let cell = collectionView.item(at: indexPath) as? TranscriptCell else { continue }
            let row = rows[indexPath.item]
            cell.rowView.show(selection: drawnSelection(ofRow: indexPath.item))
            let isBubble = RowGeometry.shape(of: row.item.kind) == .bubble
            cell.rowView.isBubbleSelected = isBubble
                && (row.item.messageID.map(bubbleSelection.contains) ?? false)
        }
    }

    func pointer(_ phase: TranscriptRowView.PointerPhase, at windowLocation: NSPoint) {
        let point = collectionView.convert(windowLocation, from: nil)
        switch phase {
        case .press:
            // The row takes the press, so the collection view must take the keyboard or Copy goes elsewhere.
            takeKeyboard()
            showFocusRing(false)
        case .dragStart:
            beginSelection(at: point, clickCount: 1)
        case .drag:
            extendSelection(to: point)
        case .click(let count, _) where count == 2:
            beginSelection(at: point, clickCount: 2)
        case .click(_, let modifiers):
            guard let hit = selectionPoint(at: point) else { return }
            click(hit.itemID, modifiers: modifiers)
        }
    }

    // MARK: Bubbles

    /// The loaded rows whose message is selected as a bubble, in reading order.
    var selectedBubbleRows: [PreparedRow] {
        bubbleSelection.isEmpty ? [] : rows.filter { $0.item.messageID.map(bubbleSelection.contains) ?? false }
    }

    /// A click on the row `id`: alone it selects that message, with Command it
    /// adds or removes it, with Shift it takes the messages from the anchor to
    /// it, replacing the range an earlier Shift click from that anchor took.
    func click(_ id: TranscriptItem.ID, modifiers: NSEvent.ModifierFlags) {
        textSelection = nil
        focus(id)
        guard let index = rows.firstIndex(where: { $0.item.id == id }),
              RowGeometry.shape(of: rows[index].item.kind) == .bubble,
              let message = rows[index].item.messageID
        else {
            setBubbles([], anchor: nil)
            return
        }
        if modifiers.contains(.shift), let anchor = bubbleAnchor,
           let from = rows.firstIndex(where: { $0.item.messageID == anchor }) {
            let range = rows[min(from, index)...max(from, index)]
                .filter { RowGeometry.shape(of: $0.item.kind) == .bubble }
                .compactMap(\.item.messageID)
            bubbleSelection = bubbleBase.union(range)
            showSelection()
        } else if modifiers.contains(.command) {
            var chosen = bubbleSelection
            if chosen.remove(message) == nil { chosen.insert(message) }
            setBubbles(chosen, anchor: message)
        } else {
            setBubbles([message], anchor: message)
        }
    }

    /// Replaces the bubble selection and the anchor a Shift click counts from.
    func setBubbles(_ chosen: Set<UUID>, anchor: UUID?) {
        bubbleSelection = chosen
        bubbleBase      = chosen
        bubbleAnchor    = anchor
        if !chosen.isEmpty { textSelection = nil }
        showSelection()
    }

    /// Space: the focused message joins or leaves the bubble selection; on any
    /// other row, or with one of its actions reached, it runs as Return does.
    func toggleFocusedBubble() {
        guard let index = focusedIndex, rows.indices.contains(index), focusedAction?.id != rows[index].item.id,
              RowGeometry.shape(of: rows[index].item.kind) == .bubble,
              rows[index].item.messageID != nil
        else { return activateFocused() }
        click(rows[index].item.id, modifiers: .command)
    }

    /// Escape, or a press on empty space: nothing stays selected, and no row keeps the focus outline.
    func clearSelections() {
        textSelection = nil
        collectionView.selectionIndexPaths = []
        setBubbles([], anchor: nil)
    }

    /// Shift with Up or Down extends a text selection by row when there is
    /// one, and otherwise the bubble selection from the focused message.
    func extend(by step: Int) {
        guard textSelection?.isEmpty != false else { return extendSelection(byRow: step) }
        let messages = rows.indices.filter {
            RowGeometry.shape(of: rows[$0].item.kind) == .bubble && rows[$0].item.messageID != nil
        }
        guard !messages.isEmpty else { return }
        guard !bubbleSelection.isEmpty, let focused = focusedIndex else {
            let start = focusedIndex.flatMap { index in messages.first { $0 >= index } } ?? messages[messages.count - 1]
            click(rows[start].item.id, modifiers: [])
            reach(start)
            return
        }
        let ahead = step > 0 ? messages.first { $0 > focused } : messages.last { $0 < focused }
        guard let next = ahead else { return }
        click(rows[next].item.id, modifiers: .shift)
        reach(next)
    }

    /// Starts a selection at `point`, in the collection view's coordinates. A
    /// double click selects the row under it whole.
    func beginSelection(at point: CGPoint, clickCount: Int) {
        guard let hit = selectionPoint(at: point),
              let index = rows.firstIndex(where: { $0.item.id == hit.itemID })
        else { return }
        select(clickCount == 2 ? TranscriptSelection(wholeOf: rows[index])
                               : TranscriptSelection(anchor: hit, focus: hit))
        focus(hit.itemID)
    }

    /// Moves the selection's free end to `point`. A point past the viewport
    /// counts as its edge, where a live row always is.
    func extendSelection(to point: CGPoint) {
        guard var selection = textSelection else { return }
        let visible = scrollView.contentView.bounds
        let clamped = CGPoint(x: point.x, y: min(max(point.y, visible.minY), visible.maxY - 1))
        guard let hit = selectionPoint(at: clamped) else { return }
        selection.focus = hit
        select(selection)
    }

    /// The row and character under `point`. Between rows it is the start of
    /// the row below; past the last row, the end of it.
    private func selectionPoint(at point: CGPoint) -> TranscriptSelection.Point? {
        let frames = layout.frames
        guard let last = rows.last, frames.count == rows.count else { return nil }
        var low = 0, high = frames.count
        while low < high {
            let middle = (low + high) / 2
            if frames[middle].maxY < point.y { low = middle + 1 } else { high = middle }
        }
        guard low < rows.count else { return .init(itemID: last.item.id, offset: last.length) }
        let id = rows[low].item.id
        guard point.y >= frames[low].minY,
              let cell = collectionView.item(at: IndexPath(item: low, section: 0)) as? TranscriptCell
        else { return .init(itemID: id, offset: 0) }
        let local = cell.rowView.convert(point, from: collectionView)
        return .init(itemID: id, offset: cell.rowView.nearestCharacter(to: local))
    }

    /// Command A inside the transcript: every loaded message as a bubble, not
    /// the app. Copying it gives the text a select all of the rows would.
    func selectAll() {
        textSelection = nil
        let ids = rows
            .filter { RowGeometry.shape(of: $0.item.kind) == .bubble }
            .compactMap(\.item.messageID)
        setBubbles(Set(ids), anchor: bubbleAnchor)
    }

    /// Selects the focused row's whole text.
    func selectFocusedMessage() {
        guard let index = focusedIndex, rows.indices.contains(index) else { return }
        select(TranscriptSelection(wholeOf: rows[index]))
    }

    /// Shift with Up or Down: the free end goes to the edge of its row, then
    /// to the far edge of the next message. With nothing selected, the focused
    /// row, or the last one, is selected whole first.
    func extendSelection(byRow step: Int) {
        guard !rows.isEmpty else { return }
        guard let selection = textSelection, !selection.isEmpty,
              let row = rows.firstIndex(where: { $0.item.id == selection.focus.itemID })
        else {
            let index = focusedIndex.flatMap { rows.indices.contains($0) ? $0 : nil } ?? rows.count - 1
            let whole = TranscriptSelection(wholeOf: rows[index])
            select(step > 0 ? whole : TranscriptSelection(anchor: whole.focus, focus: whole.anchor))
            reach(index)
            return
        }
        let edge = step > 0 ? rows[row].length : 0
        var next = selection
        if selection.focus.offset != edge {
            next.focus = .init(itemID: rows[row].item.id, offset: edge)
        } else {
            let ahead  = step > 0 ? Array(rows.indices.suffix(from: row + 1))
                                  : Array(rows.indices.prefix(row).reversed())
            guard let target = ahead.first(where: { rows[$0].item.messageID != nil }) else { return }
            next.focus = .init(itemID: rows[target].item.id, offset: step > 0 ? rows[target].length : 0)
        }
        select(next)
        if let target = rows.firstIndex(where: { $0.item.id == next.focus.itemID }) { reach(target) }
    }

    /// Focuses the row at `index` and scrolls it into view.
    private func reach(_ index: Int) {
        let path = IndexPath(item: index, section: 0)
        collectionView.selectionIndexPaths = [path]
        collectionView.scrollToItems(at: [path], scrollPosition: .nearestHorizontalEdge)
    }

    func takeKeyboard() {
        guard let window = collectionView.window, window.firstResponder !== collectionView else { return }
        window.makeFirstResponder(collectionView)
    }
}
#endif
