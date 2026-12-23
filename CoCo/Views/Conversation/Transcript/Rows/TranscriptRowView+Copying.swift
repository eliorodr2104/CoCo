#if os(macOS)
import AppKit

extension TranscriptRowView {

    /// The Copy buttons of the row's finished code blocks and of its tools' output. Another row starts them as
    /// "Copy"; the same row growing keeps a "Copied" still showing.
    func showCopyIcons(_ row: PreparedRow, keepsCopied: Bool) {
        if !keepsCopied { copiedReset?.cancel() }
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
            button.toolTip    = button.showsTitle ? "Copy code" : "Copy the command and its whole output"
            if !keepsCopied { button.setCopied(false) }
        }
        placeCopyIcons()
    }

    private func makeCopyButton() -> CopyPill {
        let button = CopyPill(frame: .zero)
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

    /// Switches the block's Copy button to "Copied" with a green check, then back.
    func showCopied(block: Int) {
        guard let button = copyIcons[block] else { return }

        for (other, pill) in copyIcons where other != block { pill.setCopied(false) }
        button.setCopied(true)
        copiedReset?.cancel()
        copiedReset = Task { [weak button] in
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            button?.setCopied(false)
        }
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
