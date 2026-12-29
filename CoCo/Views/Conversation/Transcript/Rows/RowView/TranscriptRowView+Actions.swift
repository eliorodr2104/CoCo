#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: A message's buttons

    /// Shows the message's buttons while the pointer is over the row or the keyboard is on it.
    func showMessageBar() {
        let isShown = row?.item.messageID != nil && (isHoveringRow || isOutlined)
        guard isShown || messageBar != nil else { return }

        let bar = messageBar ?? makeMessageBar()
        if isShown {
            placeMessageBar()
            bar.isHidden = false
        }
        guard window != nil, !MotionPreferences.reducesMotion else {
            bar.alphaValue = isShown ? 1 : 0
            bar.isHidden   = !isShown
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            bar.animator().alphaValue = isShown ? 1 : 0
        } completionHandler: { [weak bar] in
            MainActor.assumeIsolated {
                if let bar, bar.alphaValue == 0 { bar.isHidden = true }
            }
        }
    }

    private func makeMessageBar() -> MessageActionBar {
        let bar = MessageActionBar()
        bar.alphaValue = 0
        bar.onAction   = { [weak self] action in self?.onAction?(action) }
        bar.focus(focusedAction)
        addSubview(bar)
        messageBar = bar
        return bar
    }

    /// After the words under the agent's message, and before the time under the person's.
    func placeMessageBar() {
        guard let row, let bar = messageBar, let footer = row.geometry.footer?.offsetBy(dx: drift(of: row), dy: 0) else { return }

        let words = footerWords(of: row)
        bar.growsLeft = Self.isPersonMessage(row)
        if bar.growsLeft {
            let badge = row.geometry.badge.map { $0.width + 4 } ?? 0
            let end   = footer.maxX - RowGeometry.footerInset - badge - (words.time.map { $0.size().width + 8 } ?? 0)
            bar.frame = CGRect(x: end - bar.frame.width, y: footer.minY, width: bar.frame.width, height: footer.height)
        } else {
            // With nothing before it, its first icon and not its ground is on the column's edge.
            let start = changesLink.map { $0.frame.maxX + 6 } ?? footer.minX + (words.status.map { $0.size().width + 8 } ?? -5)
            bar.setFrameOrigin(CGPoint(x: start.rounded(), y: footer.minY))
        }
    }

    /// The footer's time, at the end of the column under the person's message. Under the agent's it leads the line,
    /// before how the turn ended when this is the last thing said in it.
    func footerWords(of row: PreparedRow) -> (time: NSAttributedString?, status: NSAttributedString?) {
        let key = FooterKey(
            item     : row.item.id,
            date     : row.item.endsGroup && style.showsTimes ? row.item.date : nil,
            turn     : row.item.turn,
            pointSize: style.captionPointSize - 1
        )
        if let footerWords, footerWords.key == key { return (footerWords.time, footerWords.status) }

        // The colours are dynamic, so kept strings still follow the appearance.
        guard Self.isPersonMessage(row) else {
            let status = TranscriptWording.footer(at: key.date, turn: key.turn).map { words in
                let status = NSMutableAttributedString(string: words, attributes: [
                    .font           : style.textFont(ofSize: key.pointSize + 1, weight: .medium),
                    .foregroundColor: TranscriptColors.quoteText,
                ])
                if let turn = key.turn, turn.ending == .failed {
                    let failure = (words as NSString).range(of: turn.label, options: .backwards)
                    status.addAttribute(.foregroundColor, value: TranscriptColors.alert, range: failure)
                }
                return status
            }
            footerWords = (key, nil, status)
            return (nil, status)
        }

        let time = key.date.map { date in
            NSAttributedString(string: TranscriptWording.time(date), attributes: [
                .font           : style.textFont(ofSize: key.pointSize),
                .foregroundColor: NSColor.tertiaryLabelColor,
            ])
        }
        footerWords = (key, time, nil)
        return (time, nil)
    }

    // MARK: What to do about a failure

    /// The buttons at the end of each box that says why a step failed.
    func showFailureActions(_ row: PreparedRow, keepsCopied: Bool) {
        var shown: Set<Int> = []
        for (index, block) in row.text.blocks.enumerated() {
            guard case .toolActions(let step) = block.kind, case .toolRun(let steps, _, _, _) = row.item.kind else { continue }

            let bar = failureActions[index] ?? makeFailureActions()
            bar.show(
                RowAction.failureActions(of: steps[step], at: step),
                isTaken: row.failure(ofStep: step).map { failure in heldPieces.contains(where: failure.isSame) } ?? false,
                accent : TranscriptColors.accent(style.theme)
            )
            if !keepsCopied { bar.reset() }
            failureActions[index] = bar
            shown.insert(index)
        }
        for (index, bar) in failureActions where !shown.contains(index) {
            bar.removeFromSuperview()
            failureActions[index] = nil
        }
        placeFailureActions()
    }

    private func makeFailureActions() -> ToolFailureActions {
        let bar = ToolFailureActions()
        bar.onAction = { [weak self] action in self?.onAction?(action) }
        bar.focus(focusedAction)
        addSubview(bar)
        return bar
    }

    func placeFailureActions() {
        guard let row else { return }

        for (index, bar) in failureActions where row.geometry.blocks.indices.contains(index) {
            bar.frame = ToolLineMetrics.box(in: row.geometry.blocks[index]).offsetBy(dx: drift(of: row), dy: 0)
        }
    }

    /// The ground of a row that failed whole, which opens and closes as one piece.
    var ground: CGRect? {
        guard let row, let header = Self.lineFrame(of: row) else { return nil }

        let bands = failures(in: row, header: header)
        guard bands.count == 1, let band = bands.first, band.minY <= header.minY, band.maxY >= row.geometry.surface.maxY - 1 else { return nil }

        return band.offsetBy(dx: drift(of: row), dy: 0)
    }

    /// Light along the outline of what failed: it can be put right. It runs as the failure comes in and as its
    /// line is opened.
    func lightFailures() {
        guard let row, let header = Self.lineFrame(of: row), let band = failures(in: row, header: header).first else { return }

        let edge = failureLight ?? NeonEdgeView()
        if failureLight == nil {
            failureLight = edge
            addSubview(edge, positioned: .below, relativeTo: nil)
        }
        edge.isHidden = false
        edge.frame    = band.offsetBy(dx: drift(of: row), dy: 0).insetBy(dx: -NeonEdgeView.room, dy: -NeonEdgeView.room)
        edge.play(head: TranscriptColors.accent(style.theme), tail: TranscriptColors.alert, radius: CoCoRadii.control)
    }

    // MARK: The icon of a thought

    /// Whether the agent is thinking in this row, whose icon then breathes.
    private func isThinking(_ row: PreparedRow) -> Bool {
        if case .toolRun(let steps, _, nil, _) = row.item.kind { return steps.last?.kind == .thought }
        return row.item.kind == .thinking
    }

    /// The icon in place of the drawn one, which `drawLineMarks` leaves out while it is there.
    func showPulse(_ row: PreparedRow) {
        guard isThinking(row), lineMorph == nil, let line = row.geometry.blocks.first else {
            pulsingIcon?.isHidden = true
            return
        }
        let view = pulsingIcon ?? PulsingIconView(frame: .zero)
        if pulsingIcon == nil {
            pulsingIcon = view
            addSubview(view)
        }
        // Room around it to swell into.
        view.frame = ToolLineMetrics.icon(in: line).insetBy(dx: -3, dy: -3)
        view.configure(
            symbolName: ToolStep.symbolName(of: .thought),
            pointSize : 12.5,
            color     : TranscriptColors.accent(style.theme)
        )
        view.isHidden = false
    }
}
#endif
