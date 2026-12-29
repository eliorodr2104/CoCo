#if os(macOS)
import AppKit
import Observation

extension TranscriptController {

    // MARK: Operations

    /// Opens `conversationID` at the remembered position, or at the end when
    /// there is none or its message is gone.
    func open(
        _ conversationID: UUID,
        assistantName: String = "CoCo",
        avatar: NSImage? = nil,
        readingAnchor: UUID? = nil,
        readingOffset: Double = 0
    ) {
        // The pictures of the conversation left are no longer wanted.
        if let shown = shownConversationID, shown != conversationID { thumbnails?.purge() }
        self.conversationID = conversationID
        openGeneration     += 1
        let generation      = openGeneration
        runningTurn         = nil
        enqueue {
            // Superseded while queued: nothing is read.
            guard generation == self.openGeneration else { return }
            do {
                let window = try await TranscriptWindow.opening(conversationID, around: readingAnchor,
                                                                from: self.source)
                guard generation == self.openGeneration else { return }
                self.assistantName  = assistantName
                self.avatar = avatar
                self.expanded    = []
                self.textSelection = nil
                self.setBubbles([], anchor: nil)
                self.focusedAction = nil
                self.newActivity = nil
                let position = readingAnchor.map { ScrollAnchor(itemID: .message($0), offset: readingOffset) }
                let replaces = self.hasShownConversation
                guard await self.apply(window, mode: .open(position)) else { return }
                self.opensAtEnd = position == nil && self.shownViewportHeight == 0
                self.hasShownConversation = true
                self.shownConversationID  = conversationID
                if replaces { self.playOpening() }
            } catch {
                guard generation == self.openGeneration else { return }
                self.problem = "Couldn’t load this conversation.\n\nDetails: \(error.localizedDescription)"
            }
        }
    }

    /// Shows `messageID` of the open conversation at the viewport's top and
    /// focuses it. A loaded message is scrolled to; any other opens the window
    /// around it with one read, not the pages between (§12.5). Search opens
    /// its results through here. A message the conversation no longer has
    /// leaves the transcript as it was and is reported in `problem`.
    func reveal(message messageID: UUID) {
        let generation = openGeneration
        enqueue {
            guard generation == self.openGeneration else { return }
            let id = TranscriptItem.ID.message(messageID)
            // A piece can be of a tool line, which is only looked for among what is loaded.
            if let id = [id, .toolRun(messageID)].first(where: { self.frameMap()[$0] != nil }), let frame = self.frameMap()[id] {
                self.setVisibleTop(frame.minY)
                self.focus(id)
                return
            }
            guard let conversationID = self.conversationID else { return }
            do {
                let window = try await TranscriptWindow.opening(conversationID, around: messageID,
                                                                from: self.source)
                guard generation == self.openGeneration, self.conversationID == conversationID else { return }
                guard window.messages.contains(where: { $0.id == messageID }) else {
                    self.problem = "That message is no longer in this conversation."
                    return
                }
                guard await self.apply(window, mode: .open(ScrollAnchor(itemID: id, offset: 0))) else { return }
                self.focus(id)
            } catch {
                guard generation == self.openGeneration else { return }
                self.problem = "Couldn’t load that message.\n\nDetails: \(error.localizedDescription)"
            }
        }
    }

    /// Shows `messageID` as `reveal(message:)` does, then tints its bubble for
    /// a moment, so the eye finds the message a quote came from.
    func revealQuoted(_ messageID: UUID) {
        reveal(message: messageID)
        enqueue { self.flash(.message(messageID)) }
    }

    private func flash(_ id: TranscriptItem.ID) {
        guard let index = rows.firstIndex(where: { $0.item.id == id }) else { return }

        // The reveal has just moved the viewport; its cells exist only after a layout.
        collectionView.layoutSubtreeIfNeeded()
        (collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell)?.rowView.flash()
    }

    /// Reads the live tail again after the store recorded something, at the
    /// next flush: calls before it share one read.
    func refresh() {
        guard flush == nil else { return }
        let wait = cadence.interval
        flush = Task {
            // A cancelled wait still flushes, so a terminal update is never dropped.
            do { try await Task.sleep(for: wait) } catch {}
            self.flush = nil
            self.enqueue { await self.readTail() }
        }
    }

    private func readTail() async {
        guard let window, window.conversationID == conversationID else { return }
        let generation = openGeneration
        do {
            let fresh = try await window.refreshingTail(from: source, reading: messageInSight)
            guard generation == openGeneration, fresh.conversationID == conversationID else { return }
            guard fresh.isAtNewest else {
                // The newest end is not loaded: nothing to apply, only the indicator to raise. Unless it was until now,
                // and its rows go.
                if window.isAtNewest {
                    guard await apply(fresh, mode: .paging) else { return }
                } else {
                    self.window = fresh
                }
                let arrived = max(0, fresh.newestSequence - window.newestSequence)
                newMessageCount += arrived
                newActivity = arrived > 0 ? .messages : newActivity ?? .statusChanges
                return
            }
            await apply(fresh, mode: .live)
        } catch {
            guard generation == openGeneration else { return }
            problem = "Couldn’t refresh the conversation.\n\nDetails: \(error.localizedDescription)"
        }
    }

    /// The message a reader further up has at the top, or the last one before what they have there; nil for one at
    /// the end, or about to be taken there by what they sent.
    private var messageInSight: UUID? {
        guard !isAtBottom, !holdsNextSent, let id = captureAnchor()?.itemID,
              let index = rows.firstIndex(where: { $0.item.id == id }) else { return nil }

        return rows[...index].last { $0.item.messageID != nil }?.item.messageID ?? rows.lazy.compactMap(\.item.messageID).first
    }

    /// Goes to the conversation's end, opening the newest window when the
    /// loaded one stops short of it. When `animated` is true, longer distances
    /// travel proportionally faster while keeping the settle crisp.
    func scrollToBottom(animated: Bool = false) {
        newActivity   = nil
        isAwayFromEnd = false
        showIndicator()
        guard window?.isAtNewest == false, let conversationID else {
            guard animated, !MotionPreferences.reducesMotion, view.window != nil else {
                isScrollingToBottom = false
                setVisibleTop(.greatestFiniteMagnitude)
                return
            }
            let clip     = scrollView.contentView
            let maximum  = max(0, layout.collectionViewContentSize.height - clip.bounds.height)
            let distance = max(0, maximum - clip.bounds.minY)
            guard distance > 1 else {
                isScrollingToBottom = false
                setVisibleTop(.greatestFiniteMagnitude)
                return
            }

            // Logarithmic duration keeps short hops smooth while making long jumps much faster.
            let duration        = min(max(0.22 + log1p(distance / 400) * 0.12, 0.22), 0.52)
            isScrollingToBottom = true
            NSAnimationContext.runAnimationGroup { context in
                context.duration       = duration
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
                clip.animator().setBoundsOrigin(NSPoint(x: 0, y: maximum))
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }

                    self.isScrollingToBottom = false
                    self.scrollView.reflectScrolledClipView(self.scrollView.contentView)
                    self.collectionView.prepareContent(in: self.collectionView.visibleRect)
                    self.noteDistanceFromEnd()
                }
            }
            return
        }
        let generation = openGeneration
        enqueue {
            guard generation == self.openGeneration else { return }
            do {
                let window = try await TranscriptWindow.opening(conversationID, around: nil, from: self.source)
                guard generation == self.openGeneration, self.conversationID == conversationID else { return }
                await self.apply(window, mode: .open(nil))
            } catch {
                guard generation == self.openGeneration else { return }
                self.problem = "Couldn’t load the latest messages.\n\nDetails: \(error.localizedDescription)"
            }
        }
    }

    /// Waits for the pending flush and every queued load and relayout. Tests
    /// and snapshots use it.
    func settle() async {
        while true {
            if let pending = flush {
                await pending.value
                continue
            }
            guard let pending = chain else { return }
            await pending.value
            if chain == pending, flush == nil { return }
        }
    }
}
#endif
