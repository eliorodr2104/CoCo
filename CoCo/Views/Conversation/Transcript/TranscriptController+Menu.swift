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
        if let passage = passage(ofRow: index) {
            add("Quote…") { [weak self] in self?.quote(passage) }
        } else if row.item.isQuotable {
            add("Reply") { [weak self] in self?.reply(toRow: index) }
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
            add(row.text.blocks[block].isCompleteCode ? "Copy Code" : "Copy Output") { [weak self] in self?.perform(.copyBlock(index: block), in: id) }
        }
        let link = actions.first { action in
            guard case .openLink(_, let linkBlock, let range) = action, linkBlock == block, let offset
            else { return false }
            return NSLocationInRange(offset - row.text.blockRanges[linkBlock].location, range)
        }
        if let link, case .openLink(let destination, _, _) = link {
            if let file = FileReference(destination) {
                if let url = url(of: file) {
                    add("Open File") { [weak self] in self?.perform(link, in: id) }
                    add("Reveal in Finder") { [weak self] in self?.workspace.reveal(url) }
                }
                add("Copy Path") { [weak self] in self?.put(self?.url(of: file)?.path ?? file.path) }
                return menu
            }
            if RowAction.openableURL(destination) != nil {
                add("Open Link") { [weak self] in self?.perform(link, in: id) }
            }
            add("Copy Link") { [weak self] in self?.put(destination) }
        }
        return menu.items.isEmpty ? nil : menu
    }

    // MARK: Replying

    /// Quotes the message at `index`: the words selected in it, which the person can then write about, or
    /// all of it at once.
    func reply(toRow index: Int) {
        guard rows.indices.contains(index), rows[index].item.isQuotable, let messageID = rows[index].item.messageID
        else { return }

        if let passage = passage(ofRow: index) {
            quote(passage)
        } else {
            let item = rows[index].item
            onReply?(MessageQuote(messageID: messageID, authorID: item.authorID, text: item.copyText))
        }
    }

    /// Copies the full source text of the row `id`.
    func copyMessage(_ id: TranscriptItem.ID) {
        guard let row = rows.first(where: { $0.item.id == id }) else { return }

        put(row.item.copyText)
    }

    /// Replies to the row `id`, as VoiceOver's Reply asks.
    func reply(to id: TranscriptItem.ID) {
        guard let index = rows.firstIndex(where: { $0.item.id == id }) else { return }

        reply(toRow: index)
    }

    /// Command R: replies to the focused message.
    func replyToFocused() {
        guard let index = focusedIndex else { return }

        reply(toRow: index)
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
