#if os(macOS)
import AppKit

extension TranscriptController {

    // MARK: Quoting a selection

    /// The selected words of the message at `index`, whatever else is selected; nil when there are none.
    func passage(ofRow index: Int) -> MessageQuote? {
        guard rows.indices.contains(index), let messageID = rows[index].item.messageID,
              let range = selectedRange(ofRow: index), range.length > 0
        else { return nil }

        let row  = rows[index]
        let text = range.length == row.length
            ? row.item.copyText
            : PreparedText.plain((row.text.string as NSString).substring(with: range))
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return nil }

        return MessageQuote(messageID: messageID, authorID: row.item.authorID, text: words)
    }

    /// Hands the passage over to whoever writes about it, and stops drawing the selection: its picture is
    /// what turns into the card.
    func quote(_ passage: MessageQuote) {
        // Opened from the menu of a window behind others, its field could not take the keyboard.
        if let window = collectionView.window, !window.isKeyWindow {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        }
        let origin      = quoteOrigin(of: passage.messageID)
        liftedSelection = textSelection
        showSelection()
        onQuote?(passage, origin)
    }

    /// Where the selection is drawn in the message now, or nil when none of it is in sight. While the
    /// selection is lifted the picture shows it all the same.
    func quoteOrigin(of messageID: UUID) -> QuoteOrigin? {
        guard let index = rows.firstIndex(where: { $0.item.messageID == messageID }),
              liftedSelection == nil || liftedSelection == textSelection,
              let range        = selectedRange(ofRow: index),
              let cell         = collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell,
              let windowHeight = collectionView.window?.frame.height
        else { return nil }

        let view    = cell.rowView
        // On the way back the words are here again until they are taken once more.
        view.returnGlyphs()
        var seen    = scrollView.contentView.bounds
        seen        = CGRect(x: seen.minX, y: visibleTop, width: seen.width, height: seen.maxY - visibleTop - max(0, bottomInset))
        let visible = view.convert(seen, from: collectionView).intersection(view.bounds)
        // Whole pixels: the soft edge of a line would show twice.
        let lines   = view.selectionRects(of: range)
            .map { view.backingAlignedRect($0.intersection(visible), options: .alignAllEdgesNearest) }
            .filter { $0.width > 0 && $0.height > 0 }
        guard !lines.isEmpty else { return nil }

        func global(_ rect: CGRect) -> CGRect {
            let inWindow = view.convert(rect, to: nil)
            return CGRect(
                x     : inWindow.minX,
                y     : windowHeight - inWindow.maxY,
                width : inWindow.width,
                height: inWindow.height
            )
        }
        let words       = view.words(of: range, in: lines)
        let isReturning = liftedSelection != nil
        return QuoteOrigin(
            lines  : lines.map(global),
            picture: view.picture(of: range, in: lines),
            words  : words.map { QuoteWord(text: $0.text, range: $0.range, frame: $0.frame.isNull ? .null : global($0.frame)) },
            extract: { [weak self, weak view] places in
                guard let self, let view, view.row?.item.messageID == messageID else { return nil }

                return self.extract(places.map { words[$0] }, of: range, in: lines, from: view, isReturning: isReturning)
                    .map { QuoteOrigin.Extract(rest: $0.rest, glyphs: $0.glyphs, frame: global($0.frame)) }
            }
        )
    }

    /// Takes `words` off the row. A card that opens has them, and the row again as soon as they are out of the
    /// way; a card that goes brings them back itself.
    private func extract(
        _ words    : [QuoteWord],
        of range   : NSRange,
        in lines   : [CGRect],
        from view  : TranscriptRowView,
        isReturning: Bool
    ) -> QuoteOrigin.Extract? {
        let ranges = words.map(\.range)
        let area   = view.backingAlignedRect(
            words.reduce(CGRect.null) { $0.union($1.frame) }.insetBy(dx: -2, dy: -2),
            options: .alignAllEdgesOutward
        )
        guard !words.isEmpty, let glyphs = view.glyphs(of: ranges, in: area) else { return nil }

        view.takeGlyphs(of: ranges)
        guard let rest = view.picture(of: range, in: lines), let ghost = view.ghost else {
            view.returnGlyphs()
            return nil
        }

        ghost.show(glyphs, in: area)
        ghost.alphaValue = isReturning ? 1 : 0
        Task {
            if isReturning {
                await ghost.fade(from: 1, to: 0, duration: 0.1)
            } else {
                try? await Task.sleep(for: .seconds(0.18))
                await ghost.fade(from: 0, to: 1, duration: 0.2)
                // Not when the card took them again meanwhile.
                if view.ghost === ghost { view.returnGlyphs() }
            }
        }
        return QuoteOrigin.Extract(rest: rest, glyphs: glyphs, frame: area)
    }

    /// Draws the selection again, or drops it once it has become a quote.
    func returnSelection(isQuoted: Bool) {
        for case let cell as TranscriptCell in collectionView.visibleItems() {
            cell.rowView.returnGlyphs()
        }
        guard liftedSelection != nil else { return }

        let isSame      = liftedSelection == textSelection
        liftedSelection = nil
        isQuoted && isSame ? select(nil) : showSelection()
    }

    /// The part of the row at `index` its view draws as selected.
    func drawnSelection(ofRow index: Int) -> NSRange? {
        liftedSelection != nil && liftedSelection == textSelection ? nil : selectedRange(ofRow: index)
    }
}
#endif
