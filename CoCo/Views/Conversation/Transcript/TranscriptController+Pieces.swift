#if os(macOS)
import AppKit

extension TranscriptController {

    // MARK: Pieces for the composer

    /// Sends the step that failed at `index` of the row at `place` into the composer, with what to ask about it.
    func sendFailure(ofStep index: Int, in place: Int) {
        let row = rows[place]
        guard let piece = row.failure(ofStep: index) else { return }

        let box = row.text.blocks.firstIndex { $0.kind == .toolHeader(index: index) }
        send(piece, from: box.map { TranscriptRowView.box(at: $0, of: row) } ?? row.geometry.surface, in: place)
    }

    /// Sends the box at `index` of the row at `place` into the composer.
    func sendPiece(ofBlock index: Int, in place: Int) {
        guard let piece = rows[place].piece(ofBlock: index) else { return }

        send(piece, from: TranscriptRowView.box(at: index, of: rows[place]), in: place)
    }

    private func send(_ piece: MessageQuote, from area: CGRect, in place: Int) {
        guard let pieceFlight else { return }

        if let load = load(piece, from: area, in: place) {
            pieceFlight.send(load)
        } else {
            // Out of sight there is nothing to see fly.
            _ = pieceFlight.onTake(piece, nil)
        }
    }

    /// Sends words of a request's card into the composer.
    func sendPart(_ part: InteractionPart, in id: TranscriptItem.ID) {
        guard let place = rows.firstIndex(where: { $0.item.id == id }), let piece = piece(of: part, in: rows[place]),
              let card = rows[place].geometry.interactionCard else { return }

        send(piece, from: part.frame.offsetBy(dx: card.minX, dy: card.minY), in: place)
    }

    private func piece(of part: InteractionPart, in row: PreparedRow) -> MessageQuote? {
        guard case .agentInteraction(let interaction) = row.item.kind else { return nil }

        return MessageQuote(messageID: interaction.id, authorID: row.item.authorID ?? interaction.id, text: part.text, kind: part.kind)
    }

    // MARK: Under the pointer

    /// What a press at `event` can take out of the chat: the selected words it is on, a box, or words of a card.
    /// Nil for anything else, for a button, and for what the message has already.
    func piece(under event: NSEvent) -> PieceGrip.Source? {
        guard let window = collectionView.window, event.window === window, let content = window.contentView,
              let hit = content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow),
              hit.isDescendant(of: collectionView), !(hit is NSControl)
        else { return nil }

        let spot = collectionView.convert(event.locationInWindow, from: nil)
        guard let place = layout.frames.firstIndex(where: { $0.contains(spot) }), rows.indices.contains(place),
              let view = rowView(at: place) else { return nil }

        let row   = rows[place]
        let point = view.convert(event.locationInWindow, from: nil)
        func source(
            _ piece    : MessageQuote?,
            from area  : CGRect,
            radius     : CGFloat,
            isLoose    : Bool,
            isSelection: Bool = false
        ) -> PieceGrip.Source? {
            guard let piece, !heldPieces.contains(where: piece.isSame) else { return nil }

            return PieceGrip.Source(
                isLoose: isLoose,
                load   : { [weak self] in self?.load(piece, from: area, radius: radius, in: place) },
                onGrab : { [weak view] in view?.pressLocation = nil },
                // In the message, the words need not stay selected here.
                onDrop : { [weak self] isTaken in if isSelection, isTaken { self?.select(nil) } }
            )
        }

        if let range = selectedRange(ofRow: place) {
            let lines = view.selectionRects(of: range)
            if lines.contains(where: { $0.contains(point) }),
               let first = row.text.blockRanges.firstIndex(where: { NSIntersectionRange($0, range).length > 0 }) {
                let area = lines.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -8, dy: -6)
                return source(row.piece(ofBlock: first, range: range), from: area, radius: 8, isLoose: true, isSelection: true)
            }
        }
        if let card = row.geometry.interactionCard {
            let inCard = CGPoint(x: point.x - card.minX - view.drift(of: row), y: point.y - card.minY)
            guard let part = view.interactionParts.values.first(where: { $0.frame.contains(inCard) }) else { return nil }

            return source(piece(of: part, in: row), from: part.frame.offsetBy(dx: card.minX, dy: card.minY), radius: part.radius, isLoose: false)
        }
        guard let block = row.text.blocks.indices.first(where: { index in
            row.text.blocks[index].isCopyable && TranscriptRowView.box(at: index, of: row).contains(point)
        }) else { return nil }

        return source(
            row.piece(ofBlock: block),
            from   : TranscriptRowView.box(at: block, of: row),
            radius : row.text.blocks[block].isCompleteCode ? CodeLanguageStyle.cornerRadius : ToolLineMetrics.boxRadius,
            isLoose: view.headers.contains { $0.contains(point) }
        )
    }

    func rowView(at place: Int) -> TranscriptRowView? {
        (collectionView.item(at: IndexPath(item: place, section: 0)) as? TranscriptCell)?.rowView
    }

    /// `piece` with a picture of what is in sight of `area`, which dims while it is away.
    private func load(
        _ piece  : MessageQuote,
        from area: CGRect,
        radius   : CGFloat = ToolLineMetrics.boxRadius,
        in place : Int
    ) -> PieceFlight.Load? {
        guard let view = rowView(at: place), let window = view.window else { return nil }

        var seen = scrollView.contentView.bounds
        seen.size.height -= max(0, bottomInset)
        let drift = view.drift(of: rows[place])
        let area  = view.backingAlignedRect(
            area.offsetBy(dx: drift, dy: 0).intersection(view.convert(seen, from: collectionView)).intersection(view.bounds),
            options: .alignAllEdgesNearest
        )
        guard area.width > 1, area.height > 1, let drawn = view.bitmapImageRepForCachingDisplay(in: area) else { return nil }

        view.cacheDisplay(in: area, to: drawn)
        guard let picture = onGround(drawn, of: view) else { return nil }

        let inWindow = view.convert(area, to: nil)
        pieceFlight?.onLift = { [weak view] isLifted in
            view?.liftedArea = isLifted ? area : nil
        }
        return PieceFlight.Load(
            quote : piece,
            image : picture,
            source: CGRect(x: inWindow.minX, y: window.frame.height - inWindow.maxY, width: inWindow.width, height: inWindow.height),
            radius: radius
        )
    }

    /// The picture with the theme's surface behind it: words alone would be lost over the chat they fly over.
    private func onGround(_ drawn: NSBitmapImageRep, of view: NSView) -> CGImage? {
        guard let image = drawn.cgImage,
              let context = QuoteLiftRenderer.context(width: image.width, height: image.height) else { return nil }

        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            context.setFillColor(TranscriptColors.codeSurface(style.theme).cgColor)
        }
        context.fill(whole)
        context.draw(image, in: whole)
        return context.makeImage()
    }
}
#endif
