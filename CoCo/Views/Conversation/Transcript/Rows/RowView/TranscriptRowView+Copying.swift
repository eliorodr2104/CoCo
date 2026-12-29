#if os(macOS)
import AppKit

extension TranscriptRowView {

    /// The Copy buttons of the row's finished code blocks and of its tools' output. Another row starts them as
    /// "Copy"; the same row growing keeps a "Copied" still showing.
    func showCopyIcons(_ row: PreparedRow, keepsCopied: Bool) {
        if !keepsCopied { resetCopied() }
        let blocks = Set(row.text.blocks.indices.filter {
            row.text.blocks[$0].isCopyable && row.geometry.blocks.indices.contains($0)
        })
        for (index, button) in copyIcons where !blocks.contains(index) {
            button.removeFromSuperview()
            copyIcons[index] = nil
        }
        for index in blocks {
            let button = copyIcons[index] ?? makeCopyButton()
            copyIcons[index]  = button
            button.tag        = index
            button.showsTitle = row.text.blocks[index].isCompleteCode
            button.toolTip    = button.showsTitle ? "Copy code" : row.text.blocks[index].kind.isOutcome ? "Copy all it said" : "Copy command"
        }
        placeCopyIcons()
    }

    private func makeCopyButton() -> ActionPill {
        let button = ActionPill(frame: .zero)
        button.target = self
        button.action = #selector(codeCopyButtonPressed(_:))
        addSubview(button)
        return button
    }

    @objc private func codeCopyButtonPressed(_ sender: NSButton) {
        onAction?(.copyBlock(index: sender.tag))
    }

    func placeCopyIcons() {
        guard let row else { return }
        for (index, button) in copyIcons where row.geometry.blocks.indices.contains(index) {
            button.frame = RowGeometry.copyControl(in: row.geometry.blocks[index], kind: row.text.blocks[index].kind)
                .offsetBy(dx: drift(of: row), dy: 0)
        }
    }

    /// Has the button of `action` say that it copied, then puts it back.
    func showCopied(_ action: RowAction) {
        let bar = row.flatMap { row in
            failureActions.first { action == .copyError(step: row.text.blocks[$0.key].kind.step ?? -1) }?.value
        }
        let button: ActionPill? = switch action {
        case .copyBlock(let block): copyIcons[block]
        case .copyMessage:          messageBar?.button(for: action)
        default:                    nil
        }
        guard bar != nil || button != nil else { return }

        resetCopied()
        bar?.showCopied()
        button?.setCopied(true)
        messageBar?.arrange()
        copiedReset = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            self?.resetCopied()
        }
    }

    private func resetCopied() {
        copiedReset?.cancel()
        copyIcons.values.forEach { $0.setCopied(false) }
        failureActions.values.forEach { $0.reset() }
        messageBar?.reset()
    }

    /// Tints the bubble for a moment and fades the tint out, so the message a
    /// quote led to is found at a glance. Nothing moves, so Reduce Motion keeps it.
    func flash() {
        guard let row else { return }
        let shape = RowGeometry.shape(of: row.item.kind)
        guard shape == .bubble || shape == .document else { return }

        flashAmount = 1
        NSAnimationContext.runAnimationGroup { context in
            context.duration       = 0.6
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().flashAmount = 0
        }
    }

    override static func defaultAnimation(forKey key: NSAnimatablePropertyKey) -> Any? {
        key == "flashAmount" ? CABasicAnimation() : super.defaultAnimation(forKey: key)
    }
}
#endif
