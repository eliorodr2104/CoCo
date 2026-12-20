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
        // The same row again, as a streamed reply grows, keeps the laid out stacks of its unchanged blocks.
        let previous    = self.row?.item.id == row.item.id && self.style == style ? self.row : nil
        let previousRow = self.row?.item.id == row.item.id ? self.row : nil
        let oldStacks   = stacks
        if previousRow == nil { isHoveringLine = false }
        if previousRow == nil { showReply(false, animated: false) }
        if previousRow == nil { endReveals() }
        if previousRow == nil { endBlurMorph() }
        let oldLine     = self.row.flatMap(Self.lineFrame(of:))
        let oldQuote    = self.row?.geometry.quote
        if previousRow == nil { flashAmount = 0 }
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
            return block.kind == .rule ? nil : RowPreparation.textStack(block.attributed(style), width: frame.width)
        }
        quoteStacks     = Self.quoteStacks(
            of        : row,
            assistantName: assistantName,
            style     : style
        )
        showThinking(row)
        showInteraction(row)
        showErrorSuggestions(row)
        showSpinner(row)
        showShimmers(row)
        showCopyIcons(row, keepsCopied: previous != nil)
        showFooterActions(row, keepsCopied: previous != nil)
        showAttachments(row)
        showChevron(row, wasExpanded: Self.isExpanded(previousRow))
        configureAccessibility(row)
        // Only when the summary or the quote moved or came and went: every other update keeps the same cursor.
        if Self.lineFrame(of: row) != oldLine || row.geometry.quote != oldQuote {
            window?.invalidateCursorRects(for: self)
        }
        needsDisplay = true
    }

    /// The blob of a thinking row, in its text's place; hidden for any other row, which stops it.
    private func showThinking(_ row: PreparedRow) {
        guard row.item.kind == .thinking else {
            thinkingBlob?.isHidden = true
            return
        }
        let blob = thinkingBlob ?? ThinkingBlobView()
        if thinkingBlob == nil {
            blob.workspace = workspace
            thinkingBlob = blob
            addSubview(blob)
        }
        blob.tint     = .labelColor
        blob.frame    = row.geometry.text
        blob.isHidden = false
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
        let content = AgentInteractionBubbleView(
            interaction   : interaction,
            style         : style,
            onAction      : { [weak self] action in
                self?.onInteractionAction?(action)
            },
            onHeightChange: { [weak self] newHeight in
                self?.onInteractionHeightChange?(interactionID, newHeight)
            }
        )
        let host: NSHostingView<AgentInteractionBubbleView>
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
    }

    /// Hosts copyable/runnable terminal command chips beneath a borderless error message row.
    private func showErrorSuggestions(_ row: PreparedRow) {
        guard case .executionFailed(_, let suggestions) = row.item.kind,
              !suggestions.isEmpty,
              let frame = row.geometry.errorSuggestions else {
            errorChipsHost?.isHidden = true
            return
        }

        let content = ErrorRecoveryChipsView(suggestions: suggestions, style: style) { [weak self] suggestion in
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
        let icon = chevron ?? makeChevron()
        chevron = icon
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
        icon.isHidden = false
        // A rotated view's frame is its bounding box, so it is placed upright and turned after.
        icon.frameCenterRotation = 0
        icon.frame = frame
        // Flipped, a positive rotation turns clockwise: the chevron that pointed right points down.
        let angle: CGFloat = isExpanded ? 90 : 0
        guard let wasExpanded, wasExpanded != isExpanded, !MotionPreferences.reducesMotion else {
            icon.frameCenterRotation = angle
            return
        }
        icon.frameCenterRotation = wasExpanded ? 90 : 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            icon.animator().frameCenterRotation = angle
        }
    }

    private func makeChevron() -> NSImageView {
        let icon = NSImageView()
        icon.image            = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
        icon.contentTintColor = .tertiaryLabelColor
        icon.imageScaling     = .scaleProportionallyDown
        icon.wantsLayer       = true
        // The row's expanded state speaks for it, and its press goes to the row.
        icon.setAccessibilityElement(false)
        addSubview(icon)
        return icon
    }

    /// The last column of the card's header.
    private func disclosureSlot(in row: PreparedRow) -> CGRect? {
        guard row.text.blocks.first?.kind == .toolSummary else { return nil }
        return Self.lineFrame(of: row).map { ToolCardMetrics.chevron(in: $0).integral }
    }

    func placePictures() {
        placeAttachments()
    }
}
#endif
