#if os(macOS)
import AppKit
import Observation

extension TranscriptController {

    // MARK: Context menu

    /// The menu for the row `id`: Copy when text is selected, Reply and the
    /// message's own items, and Copy Code or the link's items for what lies
    /// under the pointer. A press inside the selection keeps it; one outside
    /// drops it. On a selected bubble the copy takes the whole bubble
    /// selection; on any other row the bubble selection goes. `block` and
    /// `offset` are nil when the keyboard opens the menu.
    func menu(for id: TranscriptItem.ID, block: Int?, offset: Int?) -> NSMenu? {
        guard let index = rows.firstIndex(where: { $0.item.id == id }) else { return nil }
        let row = rows[index]
        takeKeyboard()
        focus(id)
        if let offset, let selected = selectedRange(ofRow: index),
           !(selected.location...NSMaxRange(selected)).contains(offset) {
            select(nil)
        }
        if let message = row.item.messageID, !bubbleSelection.contains(message), !bubbleSelection.isEmpty {
            setBubbles([], anchor: nil)
        }
        let bubbles = selectedBubbleRows

        let menu = NSMenu()
        func add(_ title: String, _ run: @escaping @MainActor () -> Void) {
            let item = NSMenuItem(title: title, action: #selector(runMenuItem(_:)), keyEquivalent: "")
            item.target            = self
            item.representedObject = MenuAction(run: run)
            menu.addItem(item)
        }
        if textSelection?.isEmpty == false {
            add("Copy") { [weak self] in self?.copySelection() }
        }
        if let quote = quote(ofRow: index) {
            add("Reply") { [weak self] in self?.onReply?(quote) }
        }
        if bubbles.count > 1 {
            add("Copy \(bubbles.count) Messages") { [weak self] in self?.copySelection() }
        } else if row.item.messageID != nil {
            add("Copy Message") { [weak self] in self?.put(row.item.copyText) }
        }
        if RowGeometry.shape(of: row.item.kind) == .bubble, row.item.messageID != nil {
            add("Select Message") { [weak self] in self?.click(id, modifiers: []) }
        }
        let actions = RowAction.actions(in: row.text)
        if let block, actions.contains(.copyBlock(index: block)) {
            add("Copy Code") { [weak self] in self?.perform(.copyBlock(index: block), in: id) }
        }
        let link = actions.first { action in
            guard case .openLink(_, let linkBlock, let range) = action, linkBlock == block, let offset
            else { return false }
            return NSLocationInRange(offset - row.text.blockRanges[linkBlock].location, range)
        }
        if let link, case .openLink(let destination, _, _) = link {
            if RowAction.openableURL(destination) != nil {
                add("Open Link") { [weak self] in self?.perform(link, in: id) }
            }
            add("Copy Link") { [weak self] in self?.put(destination) }
        }
        return menu.items.isEmpty ? nil : menu
    }

    // MARK: Replying

    /// What a reply to the row at `index` quotes: the selected text when the
    /// selection lies inside that message and holds more than blank space, else
    /// the message's whole text. Nil for a row a reply does not quote (`TranscriptItem.isQuotable`).
    func quote(ofRow index: Int) -> MessageQuote? {
        guard rows.indices.contains(index), rows[index].item.isQuotable, let messageID = rows[index].item.messageID
        else { return nil }

        let row      = rows[index]
        var selected = ""
        if let selection = textSelection, !selection.isEmpty,
           selection.anchor.itemID == row.item.id, selection.focus.itemID == row.item.id,
           let span = selection.span(in: rows) {
            selected = span.text(in: rows).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return MessageQuote(
            messageID     : messageID,
            authorID: row.item.authorID,
            text          : selected.isEmpty ? row.item.copyText : selected
        )
    }

    /// Copies the full source text of the row `id`.
    func copyMessage(_ id: TranscriptItem.ID) {
        guard let row = rows.first(where: { $0.item.id == id }) else { return }

        put(row.item.copyText)
    }

    /// Replies to the row `id`, as VoiceOver's Reply asks.
    func reply(to id: TranscriptItem.ID) {
        guard let index = rows.firstIndex(where: { $0.item.id == id }), let quote = quote(ofRow: index)
        else { return }

        onReply?(quote)
    }

    /// Command R: replies to the focused message.
    func replyToFocused() {
        guard let index = focusedIndex, let quote = quote(ofRow: index) else { return }

        onReply?(quote)
    }

    /// Shift F10 or the context menu key: the focused row's menu, under its surface.
    func showMenuForFocusedRow() {
        guard let index = focusedIndex, rows.indices.contains(index),
              let cell = collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell,
              let menu = menu(for: rows[index].item.id, block: nil, offset: nil)
        else { return }
        let surface = rows[index].geometry.surface
        presentsMenu(menu, CGPoint(x: surface.minX, y: surface.maxY + 4), cell.rowView)
    }

    @objc
    private func runMenuItem(_ sender: NSMenuItem) {
        (sender.representedObject as? MenuAction)?.run()
    }

    private func put(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
#endif
