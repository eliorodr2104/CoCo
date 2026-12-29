#if os(macOS)
import AppKit
import Observation

extension TranscriptController {

    // MARK: Keyboard and copy

    var focusedIndex: Int? { collectionView.selectionIndexPaths.first?.item }

    func showFocusRing(_ shown: Bool) {
        guard shown != showsFocusRing else { return }
        showsFocusRing = shown
        for indexPath in collectionView.indexPathsForVisibleItems() {
            (collectionView.item(at: indexPath) as? TranscriptCell)?.rowView.showsFocusRing = shown
        }
    }

    func focus(_ id: TranscriptItem.ID) {
        guard let index = rows.firstIndex(where: { $0.item.id == id }) else { return }
        collectionView.selectionIndexPaths = [IndexPath(item: index, section: 0)]
    }

    func moveFocus(by step: Int) {
        guard !rows.isEmpty else { return }
        var next = min(max(0, (focusedIndex ?? (step > 0 ? -1 : rows.count)) + step), rows.count - 1)
        // A separator is a heading between rows, not a stop for the keyboard, unless it opens.
        while rows[next].item.isSeparator, rows[next].item.disclosure == nil, rows.indices.contains(next + step) {
            next += step
        }
        let path = IndexPath(item: next, section: 0)
        setFocusedAction(nil)
        collectionView.selectionIndexPaths = [path]
        collectionView.scrollToItems(at: [path], scrollPosition: .nearestHorizontalEdge)
        if let cell = collectionView.item(at: path) {
            NSAccessibility.post(element: cell.view, notification: .focusedUIElementChanged)
        }
    }

    /// Moves through the focused row's actions; past either end, back to the row.
    func moveActionFocus(by step: Int) {
        guard let index = focusedIndex, rows.indices.contains(index) else { return }
        let row     = rows[index]
        let actions = RowAction.actions(in: row)
        guard !actions.isEmpty else { return }
        let current = focusedAction?.id == row.item.id
            ? focusedAction.flatMap { focused in actions.firstIndex(of: focused.action) }
            : nil
        let next = (current ?? (step > 0 ? -1 : actions.count)) + step
        setFocusedAction(actions.indices.contains(next) ? (row.item.id, actions[next]) : nil)
    }

    private func setFocusedAction(_ focused: (id: TranscriptItem.ID, action: RowAction)?) {
        let touched = Set([focusedAction?.id, focused?.id].compactMap { $0 })
        focusedAction = focused
        reconfigureVisible(touched)
    }

    func activateFocused() {
        guard let index = focusedIndex, rows.indices.contains(index) else { return }
        let id = rows[index].item.id
        if let focused = focusedAction, focused.id == id {
            perform(focused.action, in: id)
        } else if rows[index].item.disclosure != nil {
            toggle(id)
        } else if case .agentInteraction(let card) = rows[index].item.kind, card.isResolved {
            toggle(id)
        } else if case .agentInteraction(let card) = rows[index].item.kind, card.isPending, !card.isPermission {
            // Into the question, whose answers have keys of their own.
            let cell = collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell
            cell?.rowView.interactionHost?.takeKeyboard()
        }
    }


    func perform(_ action: RowAction, in id: TranscriptItem.ID) {
        guard let place = rows.firstIndex(where: { $0.item.id == id }) else { return }

        let row = rows[place]
        switch action {
        case .copyBlock, .copyError, .copyMessage:
            guard let text = row.copyText(of: action) else { return }

            put(text)
            (collectionView.item(at: IndexPath(item: place, section: 0)) as? TranscriptCell)?.rowView.showCopied(action)
        case .togglePlanStep(let index):
            if case .event(let event) = id { toggle(.planStep(event: event, index: index)) }
        case .askToFix(let index):
            sendFailure(ofStep: index, in: place)
        case .addPiece(let index):
            sendPiece(ofBlock: index, in: place)
        case .reply:
            reply(toRow: place)
        case .replay:
            if let messageID = row.item.messageID { onReplay?(messageID) }
        case .fork:
            if let messageID = row.item.messageID { onFork?(messageID) }
        case .openLink(let destination, _, _):
            openLink(destination)
        case .openQuote(let index):
            guard row.item.quotes.indices.contains(index) else { return }
            // The keyboard follows the reader to the quoted message, so this row keeps no action outlined.
            setFocusedAction(nil)
            let quote = row.item.quotes[index]
            if quote.anchor != nil, let onOpenComment { onOpenComment(quote) } else { revealQuoted(quote.messageID) }
        case .openAttachment(let index, let tile):
            if let file = AttachmentShelf.tile(tile, of: index, in: row.text) { onOpenAttachment?(file) }
        }
    }

    /// Opens what an agent links to: a place in CoCo, a file or a page.
    func openLink(_ destination: String) {
        if onOpenAppLink?(destination) == true { return }
        if let file = FileReference(destination) { return open(file) }
        guard let url = RowAction.openableURL(destination) else { return }

        workspace.open(url)
    }

    /// Shows the file in CoCo, or else in its own app, at the line the link names if that app can. One that could run is
    /// only shown in the Finder then: an agent wrote the link.
    func open(_ file: FileReference) {
        if let url = file.url(in: workingDirectory?()), onOpenFile?(url, file.line, file.column) == true { return }
        guard let url = url(of: file) else { return NSSound.beep() }

        if FileReference.runs(url) {
            workspace.reveal(url)
        } else {
            workspace.open(url, line: file.line)
        }
    }

    /// Where `file` is, if it is there.
    func url(of file: FileReference) -> URL? {
        file.url(in: workingDirectory?()).flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    }

    /// Copies the selected text, else the selected bubbles' source in reading
    /// order, else the focused row.
    func copySelection() {
        let text: String
        let bubbles = selectedBubbleRows
        if let selection = textSelection, !selection.isEmpty, let span = selection.span(in: rows) {
            text = span.text(in: rows)
        } else if !bubbles.isEmpty {
            text = bubbles.map(\.item.copyText).joined(separator: "\n\n")
        } else if let index = focusedIndex, rows.indices.contains(index) {
            text = rows[index].item.copyText
        } else {
            return
        }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
#endif
