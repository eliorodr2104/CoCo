#if os(macOS)
import AppKit
import SwiftUI

extension TranscriptRowView {

    func configure(
        _ row     : PreparedRow,
        style     : TranscriptStyle,
        assistantName: String,
        avatar    : NSImage?,
        selection : NSRange?
    ) {
        made            = row
        let row         = row.placed(in: bounds.width)
        // Made for another width, a line that has not to wrap anew is where it was put for that already.
        let isDrawn     = shows(row, style: style, assistantName: assistantName, avatar: avatar, selection: selection)
        // The same row again, as a streamed reply grows, keeps the laid out stacks of its unchanged blocks.
        let previous    = self.row?.item.id == row.item.id && self.style == style ? self.row : nil
        let oldWords    = changesLine(to: row) ? lineImage() : nil
        let folding     = foldingPlan(to: row)
        let previousRow = self.row?.item.id == row.item.id ? self.row : nil
        let oldStacks   = stacks
        if previousRow == nil { isHoveringLine = false }
        if previousRow == nil { endArrivals() }
        if previousRow == nil { endBlurMorph() }
        if previousRow == nil { endLineMorph() }
        if previousRow == nil { endHandoff() }
        if previousRow == nil || previousRow?.item.kind != row.item.kind || previousRow?.geometry != row.geometry { endPlanFold() }
        if previousRow == nil || previousRow?.text != row.text { endModelChange() }
        if previousRow == nil { hoveredPlanStep = nil }
        let oldLine     = self.row.flatMap(Self.lineFrame(of:))
        let oldQuotes   = self.row?.geometry.quotes ?? []
        if previousRow == nil { flashAmount = 0 }
        if previousRow == nil { codeOffsets = [:] }
        if previousRow?.text != row.text { hover(over: nil) }
        if previousRow?.text != row.text || previousRow?.geometry != row.geometry { litCommit = nil }
        let hadLinks    = placedLinks?.isEmpty == false
        placedLinks     = nil
        self.row        = row
        self.style      = style
        self.assistantName = assistantName
        self.avatar     = avatar
        self.selection  = selection
        ranges          = row.text.blockRanges
        stacks          = zip(row.text.blocks, row.geometry.blockTexts).enumerated().map { index, pair in
            let (block, frame) = pair
            if let previous, oldStacks.indices.contains(index), previous.text.blocks.indices.contains(index),
               previous.text.blocks[index] == block, previous.geometry.blockTexts[index].width == frame.width {
                return oldStacks[index]
            }
            return block.kind == .rule || block.string.isEmpty && block.kind.isOutcome ? nil : RowPreparation.textStack(block.attributed(style), width: frame.width)
        }
        quoteStacks     = Self.quoteStacks(of: row, style: style)
        showInteraction(row)
        showErrorSuggestions(row)
        showShimmers(row)
        showCopyIcons(row, keepsCopied: previous != nil)
        showFailureActions(row, keepsCopied: previous != nil)
        showPulse(row)
        showPlanRail(row, isSame: previous != nil)
        placeMessageBar()
        showAttachments(row)
        showChevron(row, wasExpanded: Self.isExpanded(previousRow))
        configureAccessibility(row)
        // Only when the summary or a quote moved or came and went: every other update keeps the same cursor.
        if Self.lineFrame(of: row) != oldLine || row.geometry.quotes != oldQuotes || hadLinks
            || planRail?.isHidden == false && previousRow?.geometry != row.geometry
            || row.text.blocks.contains(where: { $0.isCopyable || $0.runs.contains { $0.link != nil } }) {
            window?.invalidateCursorRects(for: self)
        }
        if !isDrawn { needsDisplay = true }
        if previousRow == nil { failureLight?.stop() }
        if let previousRow, Self.saysMore(of: row, than: previousRow) {
            // Once the line has opened, which uncovers it bit by bit and would cut the light.
            let opens = previousRow.item.disclosure != row.item.disclosure && !MotionPreferences.reducesMotion
            Task { [weak self] in
                if opens { try? await Task.sleep(for: .seconds(TranscriptCell.motion)) }
                guard let self, self.row?.item.id == row.item.id, self.row?.item.disclosure == row.item.disclosure else { return }

                self.lightFailures()
            }
        }
        if let previousRow, case .assistantReply = row.item.kind { fadeInArrival(after: previousRow) }
        if oldWords != nil { morphLine(from: oldWords) }
        if let folding { playPlanFold(from: folding) }
    }

    /// Whether all that is drawn for these is on screen. Where the geometry is the same, so is what each text was wrapped for.
    private func shows(
        _ row        : PreparedRow,
        style        : TranscriptStyle,
        assistantName: String,
        avatar       : NSImage?,
        selection    : NSRange?
    ) -> Bool {
        guard let shown = self.row else { return false }

        return shown.geometry == row.geometry && shown.item == row.item && shown.text == row.text && self.style == style
            && self.assistantName == assistantName && self.avatar === avatar && self.selection == selection
    }

    /// Whether `row` has a failure that `previous` had not, or shows it whole for the first time.
    private static func saysMore(of row: PreparedRow, than previous: PreparedRow) -> Bool {
        func failures(_ row: PreparedRow) -> Int {
            if case .toolRun(let steps, _, _, _) = row.item.kind { steps.count { $0.state == .failed } } else { 0 }
        }
        return failures(row) > failures(previous) || failures(row) > 0 && row.item.disclosure == true && previous.item.disclosure == false
    }

    /// Hosts the SwiftUI tailless bubble for an expanded agent interaction row.
    private func showInteraction(_ row: PreparedRow) {
        guard case .agentInteraction(let interaction) = row.item.kind,
              !interaction.isCollapsed,
              let cardFrame = row.geometry.interactionCard else {
            interactionHost?.isHidden = true
            return
        }

        let interactionID = interaction.id
        let content = InteractionCard(bubble: AgentInteractionBubbleView(
            interaction   : interaction,
            style         : style,
            onAction      : { [weak self] action in
                self?.onInteractionAction?(action)
            },
            onHeightChange: { [weak self] newHeight in
                self?.cardHeight = newHeight
            },
            onPlacePart   : { [weak self] part in
                self?.interactionParts[part.id] = part
            },
            onAddPart     : { [weak self] part in
                self?.onAddPart?(part)
            }
        ), isAtEnd: isAtEnd)
        if shownInteraction != interactionID {
            shownInteraction = interactionID
            interactionParts = [:]
            cardHeight       = nil
        }
        let host: NSHostingView<InteractionCard>
        if let existing = interactionHost {
            host = existing
            host.rootView = content
        } else {
            host = NSHostingView(rootView: content)
            host.wantsLayer = true
            host.layer?.backgroundColor = NSColor.clear.cgColor
            interactionHost = host
            addSubview(host)
        }
        host.frame    = cardFrame
        host.isHidden = false
        tellCardHeight()
    }

    /// Hands on how high the card is, once the row is made for the width it has: until then the row's height is still that
    /// of another, and is measured anew with the rest of it.
    func tellCardHeight() {
        guard let height = cardHeight, let shownInteraction, made?.geometry.rowWidth == bounds.width.rounded() else { return }

        cardHeight = nil
        onInteractionHeightChange?(shownInteraction, height)
    }

    /// Hosts copyable/runnable terminal command chips beneath a borderless error message row.
    private func showErrorSuggestions(_ row: PreparedRow) {
        guard case .executionFailed(_, let suggestions) = row.item.kind,
              !suggestions.isEmpty,
              let frame = row.geometry.errorSuggestions else {
            errorChipsHost?.isHidden = true
            return
        }

        let content = ErrorRecoveryChipsView(suggestions: suggestions, style: style, isAtEnd: isAtEnd) { [weak self] suggestion in
            self?.onRunTerminalCommand?(suggestion)
        }
        let host: NSHostingView<ErrorRecoveryChipsView>
        if let existing = errorChipsHost {
            host = existing
            host.rootView = content
        } else {
            host = NSHostingView(rootView: content)
            host.wantsLayer = true
            host.layer?.backgroundColor = NSColor.clear.cgColor
            errorChipsHost = host
            addSubview(host)
        }
        host.frame    = frame
        host.isHidden = false
    }


    /// Whether `row` is open, or nil when it is no row that opens.
    private static func isExpanded(_ row: PreparedRow?) -> Bool? {
        row?.item.disclosure
    }

    /// The chevron over a tool line's or a hand-back row's disclosure slot. The same line opening or
    /// closing turns it with a short rotation; Reduce Motion turns it at once.
    private func showChevron(_ row: PreparedRow, wasExpanded: Bool?) {
        guard let isExpanded = Self.isExpanded(row), let frame = disclosureSlot(in: row) else {
            chevron?.isHidden = true
            return
        }
        let icon = chevron ?? DisclosureChevron()
        if chevron == nil {
            chevron = icon
            addSubview(icon)
        }
        icon.isHidden = false
        icon.frame    = frame
        icon.show(isOpen: isExpanded, animated: wasExpanded != nil && !MotionPreferences.reducesMotion)
    }

    /// Right after the line's words.
    private func disclosureSlot(in row: PreparedRow) -> CGRect? {
        guard row.text.blocks.first?.kind == .toolSummary else { return nil }
        return row.item.disclosure == nil ? nil : row.geometry.blocks.first.map { line in
            ToolLineMetrics.chevron(in: line).integral
        }
    }

    func placePictures() {
        placeAttachments()
    }

    func placeCards() {
        if let card = row?.geometry.interactionCard { interactionHost?.frame = card }
        if let chips = row?.geometry.errorSuggestions { errorChipsHost?.frame = chips }
    }

    /// Lays out what has another width in each: a table and the lines that are cut, which takes a fraction of a
    /// millisecond, and puts what follows such a line after it. Any other text has the width it was made for.
    func placeTexts() {
        guard let row else { return }

        for (stack, frame) in zip(stacks, row.geometry.blockTexts) {
            guard let (_, manager, container) = stack, container.size.width != frame.width else { continue }

            let last = container.size.width
            container.size.width = frame.width
            manager.ensureLayout(for: container)
            // A cell that takes another number of lines waits for the row to have the height for it.
            if manager.usedRect(for: container).height.rounded(.up) != frame.height { container.size.width = last }
        }
        if let slot = disclosureSlot(in: row) { chevron?.frame = slot }
        showShimmers(row)
    }
}
#endif
