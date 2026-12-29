#if os(macOS)
import AppKit
import Observation

extension TranscriptController {

    // MARK: Collection view

    func assemble() {
        collectionView.collectionViewLayout = layout
        collectionView.dataSource           = self
        collectionView.delegate             = self
        collectionView.isSelectable         = true
        collectionView.allowsMultipleSelection = false
        collectionView.backgroundColors     = [.clear]
        collectionView.register(TranscriptCell.self, forItemWithIdentifier: TranscriptCell.identifier)
        collectionView.setAccessibilityLabel("Conversation")
        collectionView.onMove     = { [weak self] step in self?.moveFocus(by: step) }
        collectionView.onMoveAction = { [weak self] step in self?.moveActionFocus(by: step) }
        collectionView.onActivate = { [weak self] in self?.activateFocused() }
        collectionView.onCopy     = { [weak self] in self?.copySelection() }
        collectionView.onExtend   = { [weak self] step in self?.extend(by: step) }
        collectionView.onSelectAll     = { [weak self] in self?.selectAll() }
        collectionView.onToggle        = { [weak self] in self?.toggleFocusedBubble() }
        collectionView.onClear         = { [weak self] in self?.clearSelections() }
        collectionView.onPress         = { [weak self] count in self?.pressedAgain(count) ?? false }
        collectionView.onKeyboard      = { [weak self] in self?.showFocusRing(true) }
        collectionView.onSelectMessage = { [weak self] in self?.selectFocusedMessage() }
        collectionView.onContextMenu   = { [weak self] in self?.showMenuForFocusedRow() }
        collectionView.onScrollToEnd   = { [weak self] in self?.scrollToBottom() }
        collectionView.onReply         = { [weak self] in self?.replyToFocused() }

        scrollView.documentView          = collectionView
        scrollView.hasVerticalScroller   = true
        scrollView.drawsBackground       = false
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        indicator.isBordered     = false
        indicator.font           = .systemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        indicator.image          = NSImage(systemSymbolName: "arrow.down", accessibilityDescription: nil)
        indicator.imagePosition  = .imageLeading
        indicator.imageHugsTitle = true
        indicator.alignment      = .center
        indicator.target         = self
        indicator.action         = #selector(indicatorPressed)
        indicator.toolTip        = "Jump to the latest message."
        indicator.translatesAutoresizingMaskIntoConstraints = false

        indicatorPill.isHidden = true
        indicatorPill.translatesAutoresizingMaskIntoConstraints = false

        var constraints: [NSLayoutConstraint] = [
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            indicatorPill.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            indicatorPill.heightAnchor.constraint(equalToConstant: Self.indicatorHeight),
        ]

        if #available(macOS 26.0, *), let glass = indicatorPill as? NSGlassEffectView {
            // `NSGlassEffectView` sizes and z-orders `contentView` inside its glass layer.
            glass.contentView = indicator
        } else {
            indicatorPill.addSubview(indicator)
            // The button fills the capsule, so the whole capsule takes the click, not only its label.
            constraints.append(contentsOf: [
                indicator.leadingAnchor.constraint(equalTo: indicatorPill.leadingAnchor),
                indicator.trailingAnchor.constraint(equalTo: indicatorPill.trailingAnchor),
                indicator.topAnchor.constraint(equalTo: indicatorPill.topAnchor),
                indicator.bottomAnchor.constraint(equalTo: indicatorPill.bottomAnchor),
            ])
        }

        view.addSubview(scrollView)
        view.addSubview(indicatorPill)
        NSLayoutConstraint.activate(constraints)
        let indicatorWidth = indicatorPill.widthAnchor.constraint(equalToConstant: 0)
        indicatorWidth.isActive = true
        self.indicatorWidth     = indicatorWidth
        let indicatorBottom = indicatorPill.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12)
        indicatorBottom.isActive = true
        self.indicatorBottom     = indicatorBottom

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSView.boundsDidChangeNotification,
                                            object: scrollView.contentView, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.didScroll() }
        })
        scrollView.contentView.postsFrameChangedNotifications = true
        observers.append(center.addObserver(forName: NSView.frameDidChangeNotification,
                                            object: scrollView.contentView, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.didResize() }
        })
    }

    /// Height of the indicator's capsule.
    static let indicatorHeight: CGFloat = 32

    func setHeights() {
        layout.heights  = rows.map(\.geometry.height)
        layout.widths   = rows.map(\.geometry.rowWidth)
        layout.spacings = rows.indices.map { index in
            index == 0 ? 0 : RowSpacing.between(rows[index - 1].item, and: rows[index].item)
        }
    }

    func configure(_ cell: TranscriptCell, at index: Int) {
        let row = rows[index]
        let id  = row.item.id
        cell.rowView.thumbnails = thumbnails
        cell.rowView.heldPieces = heldPieces
        cell.rowView.configure(
            row,
            style: style,
            assistantName: assistantName,
            avatar: row.item.authorID == nil ? nil : avatar,
            selection: drawnSelection(ofRow: index)
        )
        showChanges(in: cell, at: index)
        cell.rowView.focusedAction = focusedAction?.id == id ? focusedAction?.action : nil
        cell.rowView.showsFocusRing = showsFocusRing
        cell.rowView.isBubbleSelected = row.item.messageID.map(bubbleSelection.contains) ?? false
        cell.isHeld = row.item.messageID.map(heldMessages.contains) == true
        cell.rowView.onPointer  = { [weak self] phase, location in self?.pointer(phase, at: location) }
        cell.rowView.onPress    = { [weak self] count in self?.pressedAgain(count) ?? false }
        cell.rowView.onActivate = { [weak self] in self?.toggle(id) }
        cell.rowView.onAction   = { [weak self] action in self?.perform(action, in: id) }
        cell.rowView.onMenu     = { [weak self] block, offset in self?.menu(for: id, block: block, offset: offset) }
        cell.rowView.onAddPart = { [weak self] part in self?.sendPart(part, in: id) }
        cell.rowView.onInteractionAction = { [weak self] action in
            if case .toggleCollapse = action { self?.lastToggled = id }
            self?.onInteractionAction?(action)
        }
        cell.rowView.onInteractionHeightChange = { [weak self] interactionID, height in
            self?.updateInteractionHeight(height, for: interactionID)
        }
        cell.rowView.onRunTerminalCommand = { [weak self] suggestion in
            self?.onRunTerminalCommand?(suggestion)
        }
    }


    func reconfigureVisible(_ ids: Set<TranscriptItem.ID>) {
        guard !ids.isEmpty else { return }
        for indexPath in collectionView.indexPathsForVisibleItems() where rows.indices.contains(indexPath.item) {
            let row = rows[indexPath.item]
            guard ids.contains(row.item.id), let cell = collectionView.item(at: indexPath) as? TranscriptCell
            else { continue }
            configure(cell, at: indexPath.item)
        }
    }

    /// How far each row on screen is from its place, which is only so while rows slide.
    func slidingShifts() -> [TranscriptItem.ID: CGFloat] {
        rows.indices.reduce(into: [:]) { shifts, index in
            guard let cell = collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell else { return }
            shifts[rows[index].item.id] = cell.slidingShift ?? 0
        }
    }

    /// Slides each row on screen from where it was seen, which is `shifts` off where it was `drawn` when rows were
    /// sliding already, to where it now is: a line that grew opens downwards from its old height as its card fades in,
    /// and one that shrank folds `folding`, the card it lost, up and out. Reduce Motion places them at once.
    func slideRows(
        toggled id: TranscriptItem.ID,
        from drawn: [TranscriptItem.ID: CGRect],
        drawnTop  : CGFloat,
        shifts    : [TranscriptItem.ID: CGFloat],
        folding   : NSImage?
    ) {
        guard !MotionPreferences.reducesMotion else { return }

        let top      = scrollView.contentView.bounds.minY
        let frames   = frameMap()
        let isMoving = shifts.values.contains { $0 != 0 }
        // The rows that leave the viewport slide out of it, and are not gone before they do.
        let grown    = drawn[id.row].flatMap { old in frames[id.row].map { abs($0.height - old.height) } } ?? 0
        let reach    = min(grown + (shifts.values.map(abs).max() ?? 0), scrollView.contentView.bounds.height)
        let seen     = collectionView.visibleRect.insetBy(dx: 0, dy: -reach)
        collectionView.prepareContent(in: seen)

        // A row that was not there to be seen moves as the one before it does.
        var shift = rows.lazy.compactMap { shifts[$0.item.id] }.first ?? 0
        for index in rows.indices where layout.frames.indices.contains(index) {
            let rowID = rows[index].item.id
            shift = shifts[rowID] ?? shift
            guard layout.frames[index].intersects(seen), let old = drawn[rowID],
                  let cell = collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell else { continue }

            cell.slide(
                from         : (old.minY - drawnTop) - (layout.frames[index].minY - top) + shift,
                openingFrom  : rowID == id && !isOpenCard(rows[index]) ? old.height : nil,
                isInterrupted: isMoving
            )
            if rowID == id, let folding { cell.close(folding, isInterrupted: isMoving) }
        }
    }

    /// A request's card, which stays a card as it is answered: nothing of it opens or closes, and a mask over it
    /// would cut its light.
    private func isOpenCard(_ row: PreparedRow) -> Bool {
        if case .agentInteraction(let interaction) = row.item.kind { !interaction.isCollapsed } else { false }
    }

    /// What closing the tool line `id` takes off its row, or all of it for one on a ground of its own, drawn from the cell still showing it
    /// open; nil when the line opens, is off screen, or Reduce Motion is on.
    func closingCard(
        of id  : TranscriptItem.ID,
        to next: [PreparedRow]
    ) -> NSImage? {
        guard !MotionPreferences.reducesMotion,
              let index  = rows.firstIndex(where: { $0.item.id == id }),
              let closed = next.first(where: { $0.item.id == id }), !isOpenCard(closed),
              let view   = (collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell)?.rowView,
              view.bounds.height > closed.geometry.height
        else { return nil }

        let height = view.ground == nil ? closed.geometry.height : 0
        let lost = CGRect(x: 0, y: height, width: view.bounds.width, height: view.bounds.height - height)
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: lost) else { return nil }
        view.cacheDisplay(
            in: lost,
            to: bitmap
        )
        let image = NSImage(size: lost.size)
        image.addRepresentation(bitmap)
        return image
    }

    /// Brings in the rows of a conversation that replaced another, each fading and rising on
    /// its own layer, over any row still fading out (`playClosing`), which it takes the place of. Done in
    /// AppKit on purpose: fading the hosted view from SwiftUI made the title bar above it lose sight of the
    /// content and draw itself solid until the fade ended.
    func playOpening() {
        let reduces = MotionPreferences.reducesMotion
        closingGeneration = nil
        // The open laid the cells out at the position it scrolled to, so no other layout comes first.
        for indexPath in collectionView.indexPathsForVisibleItems() {
            (collectionView.item(at: indexPath) as? TranscriptCell)?
                .playEntrance(reducesMotion: reduces, duration: 0.28)
        }
    }

    /// Fades out the rows on screen as their conversation is left, each on its own layer, from the bottom up,
    /// and keeps them hidden until an opening brings rows in. Nothing is drawn into an image. A row already
    /// fading out goes on as it was.
    func playClosing() {
        if closingGeneration == nil { closingGeneration = openGeneration }
        let visible = collectionView.indexPathsForVisibleItems().sorted(by: >)
        for (rank, indexPath) in visible.enumerated() {
            (collectionView.item(at: indexPath) as? TranscriptCell)?
                .playExit(delay: Double(min(rank, Self.closingStaggered)) * Self.closingStagger)
        }
    }

    /// Brings back the rows `playClosing` faded out when no conversation was opened since, as when the
    /// worker left is chosen again before another conversation opened; an open since brings its own rows in.
    func cancelClosing() {
        guard let closing = closingGeneration, closing == openGeneration else { return }
        playOpening()
    }

    /// How far apart the rows start fading out, from the bottom.
    static let closingStagger: CFTimeInterval = 0.02

    /// How many rows from the bottom start apart; the rest start with the last of them.
    static let closingStaggered = 4

    /// Plays the entrance on rows that arrived below every row already shown, and returns the delay of each
    /// peer row's entrance by index (`peerEntranceDelays`). A row inserted above one that stays is history, not an
    /// arrival, except a tool line, which arrives above the bubble or reply it opens. `held` rows of the person's
    /// arrive by their flights, after a scroll to the end when the reader was not there.
    @discardableResult
    func playEntrances(_ update: TranscriptUpdate, held: Int = 0, wasAtBottom: Bool = true) -> [Int: CFTimeInterval] {
        let inserted = Set(update.inserted)
        let lastKept = rows.indices.last { !inserted.contains($0) } ?? -1
        let arrivals = update.inserted.filter { index in
            // A held row shows when its flight lands, with no entrance of its own.
            if rows[index].item.messageID.map(heldMessages.contains) == true { return false }
            if case .toolRun = rows[index].item.kind { return true }
            return index > lastKept
        }
        let reduces = MotionPreferences.reducesMotion
        for index in arrivals {
            guard let cell = collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell
            else { continue }
            cell.playEntrance(reducesMotion: reduces)
            // Only for a reader who is there to see it.
            if wasAtBottom {
                cell.rowView.playHandoff()
                cell.rowView.playModelChange()
            }
        }
        return [:]
    }

}
#endif
