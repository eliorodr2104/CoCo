#if os(macOS)
import AppKit
import Observation

extension TranscriptController {

    // MARK: Scrolling

    var currentWidth: CGFloat {
        let width = scrollView.contentView.bounds.width
        return width > 0 ? width.rounded() : 600
    }

    var isAtBottom: Bool {
        let clip = scrollView.contentView.bounds
        return layout.collectionViewContentSize.height - clip.maxY < 8
    }

    /// How long the rows take to follow the composer's height (its dictation's spring, near enough for its strips),
    /// or a row's growth at the end.
    static let insetGlide = 0.38

    /// Shows the rows moving from where they were drawn, `before` the viewport's last move, to where they are now.
    /// SwiftUI animates the composer but reports only the height it ends at, so the inset and the scroll have already
    /// jumped there; the rows' layer then starts that far back and glides home on the render server, with no layout
    /// and nothing on the main thread per frame. A reader higher up, whose rows stayed put, sees nothing move.
    func glide(from before: CGFloat) {
        glide(by: scrollView.contentView.bounds.minY - before)
    }

    /// Shows the rows on screen moving up by `delta` points, which they already did, from where they were drawn.
    func glide(by delta: CGFloat) {
        guard abs(delta) > 0.5, view.window != nil, let layer = collectionView.layer,
              !MotionPreferences.reducesMotion
        else { return }
        // The rows the glide uncovers at the top, ahead of the viewport.
        collectionView.prepareContent(in: collectionView.visibleRect.insetBy(dx: 0, dy: -abs(delta)))
        // The layer moves in the clip view's coordinates, which run down when flipped.
        let glide = CABasicAnimation(keyPath: "transform.translation.y")
        glide.fromValue      = scrollView.contentView.isFlipped ? delta : -delta
        glide.toValue        = 0
        glide.isAdditive     = true
        glide.duration       = Self.insetGlide
        glide.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        // A key of its own, so a glide that starts before the last ends adds to it.
        layer.add(glide, forKey: "insetGlide.\(CACurrentMediaTime())")
    }

    /// Lays out again for new insets, keeping the end in view or the row read below the header.
    func applyInsets(previousTop: CGFloat) {
        let wasAtBottom = isAtBottom
        // At the end the end is kept, so no row is anchored: the composer's height moves with every line typed there.
        let anchor = wasAtBottom ? nil : ScrollAnchor.capture(
            frames    : zip(rows.map(\.item.id), layout.frames).map { (id: $0, frame: $1) },
            visibleTop: scrollView.contentView.bounds.minY + max(0, previousTop)
        )
        layout.topInset           = max(0, topInset)
        layout.bottomInset        = max(0, bottomInset)
        scrollView.scrollerInsets.top = max(0, topInset)
        // Sits closer to the composer box than the top of the dock fade (`dockFadeHeight = 28`),
        // dropping from 40 pt above the box down to 20 pt.
        indicatorBottom?.constant = -max(0, bottomInset - 8)
        layout.invalidateLayout()
        layoutNow()
        if wasAtBottom {
            setVisibleTop(.greatestFiniteMagnitude)
        } else if let top = anchor?.visibleTop(in: frameMap()) {
            setVisibleTop(top)
        }
        // The composer settling to its new height moves where a sent message lands.
        reportHeld()
        // A lower composer brings the end nearer with no scroll to report it.
        noteDistanceFromEnd()
    }

    /// The content height, which a snapshot sizes its view to.
    var contentHeight: CGFloat { layout.collectionViewContentSize.height }

    /// Block sizes the measurement cache holds, which a benchmark reports.
    var measuredBlockCount: Int { cache.count }

    func layoutNow() {
        sizeContent()
        collectionView.layoutSubtreeIfNeeded()
    }

    /// Places the rows in the layout and sizes the collection view to them, without laying out its cells.
    func sizeContent() {
        collectionView.frame.size.width = scrollView.contentView.bounds.width
        layout.prepare()
        collectionView.frame.size.height = layout.collectionViewContentSize.height
    }

    /// How far up the screen the rows kept since `drawn`, drawn with the viewport at `drawnTop`, now are. A short
    /// conversation sits at the viewport's bottom, so what arrives below moves the rows above with no scroll at all.
    func risen(from drawn: [TranscriptItem.ID: CGRect], drawnTop: CGFloat) -> CGFloat {
        let top = scrollView.contentView.bounds.minY
        guard let kept = rows.last(where: { drawn[$0.item.id] != nil })?.item.id,
              let before = drawn[kept],
              let after = frameMap()[kept]
        else { return top - drawnTop }

        return (before.minY - drawnTop) - (after.minY - top)
    }

    func frameMap() -> [TranscriptItem.ID: CGRect] {
        Dictionary(zip(rows.map(\.item.id), layout.frames), uniquingKeysWith: { first, _ in first })
    }

    func captureAnchor() -> ScrollAnchor? {
        let frames = zip(rows.map(\.item.id), layout.frames).map { (id: $0, frame: $1) }
        return ScrollAnchor.capture(frames: frames, visibleTop: visibleTop)
    }

    /// The first y the reader sees: the viewport's top, below `topInset`.
    var visibleTop: CGFloat { scrollView.contentView.bounds.minY + max(0, topInset) }

    /// Scrolls so `top` sits just below `topInset`, within the content.
    func setVisibleTop(_ top: CGFloat) {
        let clip    = scrollView.contentView
        let maximum = max(0, layout.collectionViewContentSize.height - clip.bounds.height)
        clip.scroll(to: NSPoint(x: 0, y: min(max(0, top - max(0, topInset)), maximum)))
        scrollView.reflectScrolledClipView(clip)
        // The collection view tiles only when its prepared rect changes, and a shorter conversation in between leaves
        // it at this one's end: back there, the cells would stay where that one had them until the reader scrolled.
        collectionView.prepareContent(in: collectionView.visibleRect)
    }

    func didScroll() {
        guard !isApplying else { return }
        let clip = scrollView.contentView.bounds
        noteDistanceFromEnd()
        if clip.minY < 400, window?.isAtOldest == false { loadOlder() }
        if layout.collectionViewContentSize.height - clip.maxY < 400, window?.isAtNewest == false { loadNewer() }
        reportWhenResting()
    }

    /// While the width moves, the rows in sight are made for it over and over, each time as soon as they were for the last
    /// one, and the others once it rests. In between, a row keeps the width it was made for (`TranscriptLayout.widths`).
    func didResize() {
        keepEndOnHeightChange()
        for case let cell as TranscriptCell in collectionView.visibleItems() { cell.rowView.isAtEnd = isAtBottom }
        resizeRest?.cancel()
        guard window != nil, resizeRelayout == nil else { return }
        // The same column in another place: the layout moves the rows, and nothing in them is made or drawn again.
        guard opensAtEnd || isOutdated(preparedWidth) else {
            if hasOutdatedRows { relayoutAtRest() }
            return
        }
        enqueue {
            self.resizeRelayout = nil
            var isApplied = true
            // A relayout before this one may have reached the width already. A chat nobody saw yet is made whole for it.
            if let window = self.window, self.isOutdated(self.preparedWidth) {
                isApplied = await self.apply(window, mode: self.opensAtEnd ? .relayout : .resize)
            }
            if self.opensAtEnd {
                self.opensAtEnd = false
                self.scrollToBottom()
            }
            // It may have moved on meanwhile, or be back where it was.
            if isApplied { self.didResize() }
        }
        resizeRelayout = chain
    }

    private func relayoutAtRest() {
        resizeRest = Task {
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            enqueue { if self.hasOutdatedRows { await self.relayout() } }
        }
    }

    private var hasOutdatedRows: Bool { rows.contains { isOutdated($0.geometry.rowWidth) } }

    /// Whether what was made for `width` is for another column than there is now.
    private func isOutdated(_ width: CGFloat) -> Bool {
        RowGeometry.column(rowWidth: width).width != RowGeometry.column(rowWidth: currentWidth).width
    }

    /// Keeps a reader at the end there when the viewport's height changes: the header above growing as the worker
    /// starts working shortens the transcript from its top, and the clip view keeps its top, so the rows on screen
    /// moved down with that edge. Scrolled to the end again, they stay where they were and only the top edge moves.
    private func keepEndOnHeightChange() {
        let clip = scrollView.contentView.bounds
        guard clip.height != shownViewportHeight else { return }
        let wasAtEnd = layout.collectionViewContentSize.height - (clip.minY + shownViewportHeight) < 8
        shownViewportHeight = clip.height
        guard wasAtEnd, !isApplying, window != nil else { return }
        setVisibleTop(.greatestFiniteMagnitude)
    }

    /// Reports the reading position once scrolling has rested for a moment.
    private func reportWhenResting() {
        restingReport?.cancel()
        restingReport = Task {
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            let frames = zip(rows.map(\.item.id), layout.frames).map { (id: $0, frame: $1) }
            let anchor = ScrollAnchor.capture(frames: frames, visibleTop: visibleTop) {
                if case .message = $0 { true } else { false }
            }
            guard case .message(let id)? = anchor?.itemID, let anchor else {
                onReadingPositionChange?(nil, 0)
                return
            }
            onReadingPositionChange?(isAtBottom ? nil : id, isAtBottom ? 0 : Double(anchor.offset))
        }
    }

    /// How far above the end the reader scrolls before the indicator offers to take them back there, and how near
    /// they come back before it goes: apart, so a hand resting on one of them does not make it flicker.
    nonisolated static let scrollToEndDistance: CGFloat = 120
    nonisolated static let backAtEndDistance  : CGFloat = 40

    nonisolated static func isAway(at distance: CGFloat, wasAway: Bool) -> Bool {
        wasAway ? distance >= backAtEndDistance : distance > scrollToEndDistance
    }

    /// Shows or hides the indicator's way back to the end as the reader leaves it or comes back, by a scroll or as
    /// what is under them gets shorter.
    func noteDistanceFromEnd() {
        let distance = layout.collectionViewContentSize.height - scrollView.contentView.bounds.maxY
        // Near enough to have what is new before one's eyes, unless it is still to be loaded.
        if newActivity != nil, distance < Self.backAtEndDistance, window?.isAtNewest != false { newActivity = nil }
        guard !isScrollingToBottom else { return }

        let away = Self.isAway(at: distance, wasAway: isAwayFromEnd)
        guard away != isAwayFromEnd else { return }
        isAwayFromEnd = away
        showIndicator()
    }

    /// Raises the indicator for what `update` brought below the reader: a row they can see, even with the end
    /// a little further down, is activity they are looking at, and raises nothing. The person's own message, sent
    /// from further up, says it went rather than counting as new.
    func noteActivity(_ update: TranscriptUpdate, followed: Bool) {
        guard !followed else { return }
        let bottom = scrollView.contentView.bounds.maxY - max(0, bottomInset)
        func unseen(_ index: Int) -> Bool { layout.frames.indices.contains(index) && layout.frames[index].minY >= bottom }
        let arrivals = (update.inserted + update.replaced).filter { rows[$0].item.messageID != nil && unseen($0) }
        let sent = arrivals.count { if case .personMessage = rows[$0].item.kind { true } else { false } }
        let arrived = arrivals.count - sent
        if arrived > 0 {
            newMessageCount += arrived
            newActivity = .messages
        } else if sent > 0, newActivity != .messages {
            newActivity = .sent
        } else if newActivity == nil,
                  update.inserted.contains(where: unseen)
                    || rows.indices.contains(where: { update.changed.contains(rows[$0].item.id) && unseen($0) }) {
            newActivity = .statusChanges
        }
    }

    /// The indicator says which kind of activity arrived, and hides with it:
    /// new messages are told in the accent colour with their count, the person's
    /// own message sent from further up and a change to a row already seen in
    /// the label colour. With nothing new it still offers the way back to a reader
    /// away from the end.
    func showIndicator() {
        switch newActivity {
        case .messages:
            indicator.title            = newMessageCount == 1 ? "1 new message" : "\(max(1, newMessageCount)) new messages"
            indicator.contentTintColor = TranscriptColors.accent(style.theme)
        case .sent:
            indicator.title            = "Message sent"
            indicator.contentTintColor = .labelColor
        case .statusChanges:
            indicator.title            = "New activity"
            indicator.contentTintColor = .labelColor
        case nil:
            indicator.title            = "Scroll to end"
            indicator.contentTintColor = .labelColor
        }
        let isVisible = newActivity != nil || isAwayFromEnd
        let nextPill  = isVisible
            ? ScrollPill(
                title      : indicator.title,
                isAccent   : newActivity == .messages,
                newMessages: newMessageCount
            )
            : nil
        if scrollPill != nextPill {
            scrollPill = nextPill
        }
        indicatorWidth?.constant = indicator.intrinsicContentSize.width + 28
        indicatorPill.isHidden   = usesExternalScrollPill || !isVisible
        indicator.setAccessibilityLabel(
            newActivity == nil ? indicator.title : "\(indicator.title). Jump to latest message"
        )
    }

    @objc
    func indicatorPressed() {
        scrollToBottom(animated: true)
    }
}
#endif
