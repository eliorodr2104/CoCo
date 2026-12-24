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
        let width = currentWidth
        let expanded = expanded
        let name = assistantName
        let style = style
        let cache = cache
        let pipeline = pipeline
        let now = Date()
        let items = await addingHistories(to: Self.project(
            window,
            expanded: expanded,
            opensToolSteps: style.opensToolSteps,
            now: now
        ))
        let interactionSizes = measureInteractions(
            in   : items,
            width: width
        )
        let errorSuggestionSizes = measureErrorSuggestions(
            in   : items,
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
            errorSuggestionSizes: errorSuggestionSizes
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
        preparedWidth = width
        problem = nil

        var previousAssistantImages: [TranscriptItem.ID: CGImage] = [:]

        switch mode {
        case .open(let position):
            rows = result.rows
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

        case .live, .paging, .relayout, .expansion:
            let update = TranscriptUpdate(from: rows.map(\.item), to: result.rows.map(\.item))
            let wasAtBottom = isAtBottom
            let anchor = captureAnchor()
            let drawnFrames = frameMap()
            let drawnTop = scrollView.contentView.bounds.minY
            lastUpdate = update
            guard !update.isEmpty || mode == .relayout else { break }
            var folding: NSImage?
            if case .expansion(let id) = mode {
                folding = closingCard(of: id, to: result.rows)
            }
            let focused = focusedIndex.flatMap { rows.indices.contains($0) ? rows[$0].item.id : nil }
            let wasTurnRunning = runningTurn != nil
            if mode == .live, wasTurnRunning {
                for indexPath in collectionView.indexPathsForVisibleItems() where rows.indices.contains(indexPath.item) {
                    let existing = rows[indexPath.item]
                    if case .assistantReply = existing.item.kind,
                       let cell = collectionView.item(at: indexPath) as? TranscriptCell,
                       let snapshot = cell.rowView.captureDocumentImage() {
                        previousAssistantImages[existing.item.id] = snapshot
                    }
                }
            }
            rows = result.rows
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
            let changed = mode == .relayout ? Set(rows.map(\.item.id)) : Set(update.changed)
            reconfigureVisible(changed)
            layout.invalidateLayout()
            layoutNow()

            if mode == .live, follows {
                setVisibleTop(.greatestFiniteMagnitude)
                // The rows on screen slide up by what arrived or grew below them, rather than jump. A reader a send
                // brought back from further up jumps to the end.
                if wasAtBottom { glide(by: risen(from: drawnFrames, drawnTop: drawnTop)) }
            } else if isNewWidth, wasAtBottom {
                // Lines that wrap anew, as when the inspector opens, leave a reader at the end there.
                setVisibleTop(.greatestFiniteMagnitude)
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
                    folding: folding
                )
                reveal(id)
            }
        }
        showSelection()
        reportHeld()
        // Scrolling while applying reports nothing, so the way back to the end is checked here.
        noteDistanceFromEnd()
        isEmpty = rows.isEmpty
        let turn = RunningTurn(rows.map(\.item))
        let finishedTurn = runningTurn != nil && turn == nil
        if turn != runningTurn { runningTurn = turn }
        if window.isAtNewest { onOpenFailure?(openFailure) }
        placeChanges()
        if mode == .live, finishedTurn {
            playFinalReplyMorph(using: previousAssistantImages)
        }
        scheduleUnsentCheck(window, now: now)
        return true
    }

    private func playFinalReplyMorph(using previousImages: [TranscriptItem.ID: CGImage]) {
        guard let targetIndex = rows.lastIndex(where: {
            if case .assistantReply = $0.item.kind { true } else { false }
        }) else { return }

        let targetID = rows[targetIndex].item.id
        collectionView.layoutSubtreeIfNeeded()
        guard let cell = collectionView.item(at: IndexPath(item: targetIndex, section: 0)) as? TranscriptCell else {
            return
        }
        cell.view.layer?.removeAnimation(forKey: "entrance")
        cell.rowView.playBlurMorph(from: previousImages[targetID])
    }

    static let resizeRelayoutInterval = Duration.milliseconds(100)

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

    func toggle(_ id: TranscriptItem.ID) {
        if case .interaction(let interactionID) = id {
            onInteractionAction?(.toggleCollapse(interactionID: interactionID))
            return
        }
        if expanded.remove(id) == nil { expanded.insert(id) }
        // Opened again, a box has the history of that moment.
        graphs = graphs.filter { $0.key.item != id }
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

            let view = AgentInteractionBubbleView(interaction: interaction, style: style) { _ in }
                .frame(width: targetWidth)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: targetWidth, height: 1000)
            host.layoutSubtreeIfNeeded()
            let fitting = host.fittingSize
            let measured = CGSize(
                width : targetWidth,
                height: max(44, fitting.height.rounded(.up))
            )
            interactionSizeCache[key] = measured
            sizes[interaction.id]     = measured
        }
        return sizes
    }

    private func measureErrorSuggestions(
        in items: [TranscriptItem],
        width   : CGFloat
    ) -> [TranscriptItem.ID: CGSize] {
        var sizes: [TranscriptItem.ID: CGSize] = [:]
        let targetWidth = max(60, RowGeometry.column(rowWidth: width).width)

        for item in items {
            guard case .executionFailed(_, let suggestions) = item.kind,
                  !suggestions.isEmpty else { continue }

            let view = ErrorRecoveryChipsView(suggestions: suggestions, style: style) { _ in }
                .frame(width: targetWidth)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: targetWidth, height: 420)
            host.layoutSubtreeIfNeeded()
            let fitting = host.fittingSize
            sizes[item.id] = CGSize(
                width : targetWidth,
                height: max(56, fitting.height.rounded(.up))
            )
        }
        return sizes
    }

    func reproject() async {
        guard let window else { return }
        await apply(window, mode: .paging)
    }
}
#endif
