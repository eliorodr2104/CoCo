#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Accessibility

    /// The row reads as a whole; a reply with structure also lists its blocks,
    /// so headings are headings and code is named as code (§3.3). The row's
    /// actions are VoiceOver actions, and a message also offers Reply. Nothing
    /// is announced when a row changes.
    func configureAccessibility(_ row: PreparedRow) {
        if case .agentInteraction(let interaction) = row.item.kind,
           !interaction.isCollapsed {
            // Expose the hosted SwiftUI controls directly to VoiceOver instead of flattening them.
            setAccessibilityElement(false)
            setAccessibilityChildren(nil)
            setAccessibilityCustomActions(nil)
            return
        }
        if case .executionFailed(_, let suggestions) = row.item.kind,
           !suggestions.isEmpty {
            setAccessibilityElement(false)
            setAccessibilityChildren(nil)
            setAccessibilityCustomActions(nil)
            return
        }
        let isMessage = row.item.messageID != nil
        setAccessibilityElement(true)
        setAccessibilityRole(row.item.disclosure != nil ? .button : .staticText)

        let isStructured = isMessage && row.text.blocks.contains { $0.kind != .text }
        setAccessibilityChildren(isStructured ? blockElements(row) : nil)

        let text    = row.text
        let actions = RowAction.actions(in: row).map { action in
            NSAccessibilityCustomAction(name: TranscriptWording.action(action, in: text)) { [weak self] in
                self?.onAction?(action)
                return true
            }
        }
        let reply   = NSAccessibilityCustomAction(name: "Reply") { [weak self] in
            self?.onReply?()
            return true
        }
        setAccessibilityCustomActions(row.item.isQuotable ? [reply] + actions : actions)
    }

    private func blockElements(_ row: PreparedRow) -> [NSAccessibilityElement] {
        zip(row.text.blocks, row.geometry.blocks).compactMap { block, frame -> NSAccessibilityElement? in
            let element = NSAccessibilityElement()
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(frame)
            switch block.kind {
            case .rule:
                return nil
            case .heading:
                // macOS 15 has no heading role; the heading is read as text there.
                if #available(macOS 26, *) {
                    element.setAccessibilityRole(.headingRole)
                } else {
                    element.setAccessibilityRole(.staticText)
                }
                element.setAccessibilityLabel(PreparedText.plain(block.string))
            case .code(let language, _, _):
                element.setAccessibilityRole(.staticText)
                element.setAccessibilityLabel(TranscriptWording.codeBlock(language: language))
                element.setAccessibilityValue(block.string)
            case .table:
                element.setAccessibilityRole(.staticText)
                element.setAccessibilityRoleDescription("table")
                element.setAccessibilityValue(PreparedText.plain(block.string).replacingOccurrences(of: "\n", with: ", "))
            case .text, .quote, .toolSummary, .toolStep, .toolOutput:
                element.setAccessibilityRole(.staticText)
                element.setAccessibilityValue(PreparedText.plain(block.string))
            case .attachments(let shelf):
                return attachmentsElement(shelf, frame: frame, in: row)
            }
            return element
        }
    }
}
#endif
