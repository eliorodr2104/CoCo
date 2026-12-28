#if os(macOS)
import AppKit
import Observation
import SwiftUI

extension TranscriptController {

    enum Mode: Equatable {
        case open(ScrollAnchor?)
        case live
        case paging
        case relayout
        /// Another width, for the rows in sight.
        case resize
        case expansion(TranscriptItem.ID)
    }

    func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = chain
        chain = Task {
            await previous?.value
            await operation()
        }
    }

    @discardableResult
    func apply(_ window: TranscriptWindow, mode: Mode) async -> Bool {
        let generation = openGeneration
        let histories = historyGeneration
        let width = currentWidth
        let expanded = expanded
        let name = assistantName
        let style = style
        let cache = cache
        let pipeline = pipeline
        let now = Date()
        let items = mode == .resize ? rows.map(\.item) : await addingHistories(to: Self.project(
            window,
            expanded: expanded,
            opensToolSteps: style.opensToolSteps,
            now: now
        ), madeIn: histories)
        let isOpening = if case .open = mode { true } else { false }
        let kept      = isOpening || mode == .relayout ? [] : rowsOutOfSight
        // None of the rows says anything new at another width, so those that are kept need no size.
        let sized     = mode == .resize ? items.filter { !kept.contains($0.id) } : items
        cardHosts     = mode == .resize ? cardHosts ?? [:] : nil
        let interactionSizes = measureInteractions(
            in   : sized,
            width: width
        )
        let errorSuggestionSizes = measureErrorSuggestions(
            in   : sized,
            width: width
        )
        let result = await RowPreparation.prepare(
            items,
            assistantName: name,
            width: width,
            style: style,
            cache: cache,
            pipeline: pipeline,
            attachmentsFolder: attachmentsFolder?(window.conversationID),
            interactionSizes: interactionSizes,
            errorSuggestionSizes: errorSuggestionSizes,
            before: isOpening ? [] : rows,
            keeping: kept
        )
        guard generation == openGeneration, window.conversationID == conversationID else { return false }

        let started = ContinuousClock.now
        self.cache.merge(result.measured)
        textSelection = textSelection?.kept(from: rows, in: result.rows)

        isApplying = true
        defer {
            isApplying = false
            cadence.record(applyDuration: ContinuousClock.now - started)
        }
        self.window = window
        let isNewWidth = preparedWidth != width
        problem = nil

        let turn         = RunningTurn(result.rows.map(\.item))
        let finishedTurn = runningTurn != nil && turn == nil
        /// The turn's last reply as it was before this, only for the one update that ends the turn.
        var lastReply: (image: CGImage, frame: CGRect)?

        switch mode {
        case .open(let position):
            take(result.rows, madeFor: width)
            setHeights()
            collectionView.reloadData()
            reloadCount += 1
            viewUpdateCount += 1
            sizeContent()
            if let position, let top = position.visibleTop(in: frameMap()) {
                setVisibleTop(top)
            } else {
                setVisibleTop(.greatestFiniteMagnitude)
            }
            collectionView.layoutSubtreeIfNeeded()
            lastUpdate = nil

        case .live, .paging, .relayout, .resize, .expansion:
            let update = TranscriptUpdate(from: rows.map(\.item), to: result.rows.map(\.item))
            let wasAtBottom = isAtBottom
            let anchor = captureAnchor()
            let drawnFrames = frameMap()
            let drawnTop = scrollView.contentView.bounds.minY
            lastUpdate = update
            guard !update.isEmpty || mode == .relayout || mode == .resize else { break }
            var folding: NSImage?
            var shifts: [TranscriptItem.ID: CGFloat] = [:]
            /// Whether the person just answered the row, or its agent went on without them.
            var isAnswered = false
            if case .expansion(let id) = mode {
                isAnswered = rows.contains { $0.item.id == id && $0.item.isPendingRequest }
                folding = closingCard(of: id, to: result.rows)
                shifts  = slidingShifts()
            }
            let focused = focusedIndex.flatMap { rows.indices.contains($0) ? rows[$0].item.id : nil }
            if mode == .live, finishedTurn, !reducesMotion(),
               let id = result.rows.last(where: Self.isReply)?.item.id,
               let index = rows.firstIndex(where: { $0.item.id == id }) {
                let cell = collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell
                lastReply = cell?.rowView.captureDocumentImage()
            }
            take(result.rows, madeFor: width)
            // Held before its cell is made, so the sent message's row never draws ahead of its flight.
            let holdsSent = mode == .live && holdSent(in: update)
            // A send flies only for a reader at the end, and keeps them there should they scroll in between.
            let follows = wasAtBottom || holdsSent
            viewUpdateCount += 1
            setHeights()
            collectionView.performBatchUpdates({
                collectionView.deleteItems(at: Set(update.removed.map { IndexPath(item: $0, section: 0) }))
                collectionView.insertItems(at: Set(update.inserted.map { IndexPath(item: $0, section: 0) }))
            }, completionHandler: nil)
            if let focused { focus(focused) }
            // Made for another width, every row on screen is another one, whatever it says.
            let changed = mode == .relayout || isNewWidth ? Set(rows.map(\.item.id)) : Set(update.changed)
            reconfigureVisible(changed)
            layout.invalidateLayout()
            layoutNow()

            if mode == .live, follows {
                setVisibleTop(.greatestFiniteMagnitude)
                // The rows on screen slide up by what arrived or grew below them, rather than jump. A reader a send
                // brought back from further up jumps to the end.
                if wasAtBottom { glide(by: risen(from: drawnFrames, drawnTop: drawnTop)) }
            } else if wasAtBottom, isNewWidth || mode == .relayout || isAnswered {
                // Lines that wrap anew, as when the inspector opens, a card that grows as an answer is written in it,
                // or the line that says the agent goes on once it is answered, leave a reader at the end there.
                setVisibleTop(.greatestFiniteMagnitude)
            } else if case .expansion(let id) = mode, let old = drawnFrames[id.row], let new = frameMap()[id.row],
                      let top = ScrollAnchor.visibleTop(
                          toggling: old,
                          to      : new,
                          from    : drawnTop + max(0, topInset),
                          isAtEnd : wasAtBottom
                      ) {
                // The row under the pointer stays there, and not the first one on screen.
                setVisibleTop(top)
            } else if let anchor, let top = anchor.visibleTop(in: frameMap()) {
                setVisibleTop(top)
            }
            if mode == .live {
                noteActivity(update, followed: follows)
                playEntrances(update, wasAtBottom: follows)
            }
            if case .expansion(let id) = mode {
                slideRows(
                    toggled: id,
                    from: drawnFrames,
                    drawnTop: drawnTop,
                    shifts: shifts,
                    folding: folding
                )
            }
        }
        showSelection()
        reportHeld()
        // Scrolling while applying reports nothing, so the way back to the end is checked here.
        noteDistanceFromEnd()
        isEmpty = rows.isEmpty
        if turn != runningTurn { runningTurn = turn }
        if window.isAtNewest { onOpenFailure?(openFailure) }
        placeChanges()
        if mode == .live, finishedTurn {
            playFinalReplyMorph(from: lastReply)
        }
        // Another width projects nothing again, so a check that is due by now is still to be made.
        if mode != .resize { scheduleUnsentCheck(window, now: now) }
        return true
    }

    private func take(_ rows: [PreparedRow], madeFor width: CGFloat) {
        self.rows     = rows
        preparedWidth = width
    }

    /// The rows more than half a viewport away from it. Only `.relayout` makes them again when they say the same: the
    /// window can hold hundreds, and those in sight would wait for them at each width an edge is dragged over.
    private var rowsOutOfSight: Set<TranscriptItem.ID> {
        let clip = scrollView.contentView.bounds
        let near = clip.insetBy(dx: 0, dy: -clip.height / 2)
        return Set(zip(rows, layout.frames).lazy.filter { $1.maxY < near.minY || $1.minY > near.maxY }.map(\.0.item.id))
    }

    private static func isReply(_ row: PreparedRow) -> Bool {
        if case .assistantReply = row.item.kind { true } else { false }
    }

    private func playFinalReplyMorph(from previous: (image: CGImage, frame: CGRect)?) {
        guard !reducesMotion(), let targetIndex = rows.lastIndex(where: Self.isReply) else { return }

        collectionView.layoutSubtreeIfNeeded()
        guard let cell = collectionView.item(at: IndexPath(item: targetIndex, section: 0)) as? TranscriptCell else {
            return
        }
        cell.view.layer?.removeAnimation(forKey: "entrance")
        cell.rowView.playBlurMorph(from: previous)
    }

    @concurrent
    private static func project(
        _ window: TranscriptWindow,
        expanded: Set<TranscriptItem.ID>,
        opensToolSteps: Bool,
        now: Date
    ) async -> [TranscriptItem] {
        ConversationProjection.project(
            window,
            expanded: expanded,
            opensToolSteps: opensToolSteps,
            calendar: .autoupdatingCurrent,
            now: now
        )
    }

    private func scheduleUnsentCheck(_ window: TranscriptWindow, now: Date) {
        unsentCheck?.cancel()
        let deadlines = window.messages
            .filter { $0.isFromPerson && $0.delivery == .savedLocally }
            .map { $0.createdAt.addingTimeInterval(DeliveryBadge.unsentGrace) }
            .filter { $0 > now }
        guard let next = deadlines.min() else { return }
        unsentCheck = Task {
            do { try await Task.sleep(for: .seconds(next.timeIntervalSince(now))) } catch { return }
            enqueue { await self.reproject() }
        }
    }

    func relayout() async {
        guard let window else { return }
        await apply(window, mode: .relayout)
    }

    func loadOlder() {
        page("Couldn’t load earlier messages.") { window, source in
            window.isAtOldest ? nil : try await window.loadingOlder(from: source)
        }
    }

    func loadNewer() {
        page("Couldn’t load later messages.") { window, source in
            window.isAtNewest ? nil : try await window.loadingNewer(from: source)
        }
    }

    private func page(
        _ failure: String,
        read: @escaping @MainActor (TranscriptWindow, any ConversationWindowSource) async throws
            -> TranscriptWindow?
    ) {
        guard !isPaging else { return }
        isPaging = true
        enqueue {
            defer { self.isPaging = false }
            guard let window = self.window else { return }
            let generation = self.openGeneration
            do {
                guard let paged = try await read(window, self.source), generation == self.openGeneration else {
                    return
                }
                await self.apply(paged, mode: .paging)
            } catch {
                guard generation == self.openGeneration else { return }
                self.problem = "\(failure)\n\nDetails: \(error.localizedDescription)"
            }
        }
    }

    /// Opens or closes again what an earlier click of a quick series did. Rows move as one opens, so what is under the
    /// pointer by then can be another row, or words that a double click would select.
    func pressedAgain(_ clickCount: Int) -> Bool {
        guard clickCount > 1 else {
            lastToggled = nil
            return false
        }
        guard let id = lastToggled else { return false }

        toggle(id)
        return true
    }

    func toggle(_ id: TranscriptItem.ID) {
        lastToggled = id
        if case .interaction(let interactionID) = id {
            onInteractionAction?(.toggleCollapse(interactionID: interactionID))
            return
        }
        if expanded.remove(id) == nil { expanded.insert(id) }
        forgetHistories(of: id)
        enqueue {
            guard let window = self.window else { return }
            await self.apply(window, mode: .expansion(id))
        }
    }

    func interactionUpdated(_ interaction: AgentInteraction) {
        // An answer leaves the card as high as it is, whatever was being written in it.
        if interaction.isCollapsed { interactionHeightOverrides.removeValue(forKey: interaction.id) }
        enqueue {
            guard var window = self.window else { return }
            window.replacingInteraction(interaction)
            await self.apply(
                window,
                mode: .expansion(.interaction(interaction.id))
            )
        }
    }

    func updateInteractionHeight(
        _ height       : CGFloat,
        for interaction: UUID
    ) {
        let rounded = max(44, height.rounded(.up))
        if let existing = interactionHeightOverrides[interaction],
           abs(existing - rounded) <= 0.5 {
            return
        }
        if let row = rows.first(where: { $0.item.id == .interaction(interaction) }),
           let card = row.geometry.interactionCard,
           abs(card.height - rounded) <= 0.5 {
            return
        }
        interactionHeightOverrides[interaction] = rounded
        enqueue {
            guard let window = self.window else { return }
            await self.apply(
                window,
                mode: .relayout
            )
        }
    }

    private func measureInteractions(
        in items: [TranscriptItem],
        width   : CGFloat
    ) -> [UUID: CGSize] {
        var sizes: [UUID: CGSize] = [:]
        let targetWidth = max(60, RowGeometry.column(rowWidth: width).width)
        let widthKey    = Int(targetWidth)

        for item in items {
            guard case .agentInteraction(let interaction) = item.kind,
                  !interaction.isCollapsed else { continue }

            if let liveHeight = interactionHeightOverrides[interaction.id] {
                sizes[interaction.id] = CGSize(
                    width : targetWidth,
                    height: liveHeight
                )
                continue
            }

            let key = InteractionSizeKey(
                interaction: interaction,
                style      : style,
                width      : widthKey
            )
            if let cached = interactionSizeCache[key] {
                sizes[interaction.id] = cached
                continue
            }

            let card     = AgentInteractionBubbleView(interaction: interaction, style: style) { _ in }
            let measured = CGSize(
                width : targetWidth,
                height: max(44, height(of: card, for: item.id, width: targetWidth))
            )
            interactionSizeCache[key] = measured
            sizes[interaction.id]     = measured
        }
        return sizes
    }

    func measureErrorSuggestions(
        in items: [TranscriptItem],
        width   : CGFloat
    ) -> [TranscriptItem.ID: CGSize] {
        var sizes: [TranscriptItem.ID: CGSize] = [:]
        let targetWidth = max(60, RowGeometry.column(rowWidth: width).width)
        let widthKey    = Int(targetWidth)

        for item in items {
            guard case .executionFailed(_, let suggestions) = item.kind,
                  !suggestions.isEmpty else { continue }

            let key = ErrorSuggestionSizeKey(
                suggestions: suggestions,
                style      : style,
                width      : widthKey
            )
            if let cached = errorSuggestionSizeCache[key] {
                sizes[item.id] = cached
                continue
            }

            let chips    = ErrorRecoveryChipsView(suggestions: suggestions, style: style) { _ in }
            let measured = CGSize(
                width : targetWidth,
                height: max(56, height(of: chips, for: item.id, width: targetWidth))
            )
            errorSuggestionSizeCache[key] = measured
            sizes[item.id]                = measured
        }
        return sizes
    }

    /// How high `card` is in as much width, asked of the host that measured it for the last one (`cardHosts`).
    private func height(of card: some View, for id: TranscriptItem.ID, width: CGFloat) -> CGFloat {
        let content    = AnyView(card.frame(width: width))
        let host       = cardHosts?[id] ?? NSHostingView(rootView: content)
        host.rootView  = content
        cardHosts?[id] = host
        return host.fittingSize.height.rounded(.up)
    }

    func reproject() async {
        guard let window else { return }
        await apply(window, mode: .paging)
    }
}
#endif
