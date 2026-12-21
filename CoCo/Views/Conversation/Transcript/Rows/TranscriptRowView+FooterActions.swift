#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Footer actions (copy & reply)

    /// Shows the bottom-left copy and reply icon buttons on borderless assistant replies.
    func showFooterActions(
        _ row      : PreparedRow,
        keepsCopied: Bool
    ) {
        if !keepsCopied {
            footerCopyReset?.cancel()
        }
        guard RowGeometry.shape(of: row.item.kind) == .document,
              let footer = row.geometry.footer else {
            footerCopyButton?.isHidden  = true
            footerReplyButton?.isHidden = true
            return
        }

        let copyButton  = footerCopyButton ?? makeFooterButton(
            symbolName: "doc.on.doc",
            toolTip   : "Copy message",
            action    : #selector(footerCopyPressed)
        )
        let replyButton = footerReplyButton ?? makeFooterButton(
            symbolName: "arrowshape.turn.up.left",
            toolTip   : "Reply",
            action    : #selector(footerReplyPressed)
        )
        footerCopyButton  = copyButton
        footerReplyButton = replyButton

        if !keepsCopied {
            copyButton.image = Self.footerCopySymbol(copied: false)
        }
        copyButton.isHidden  = false
        replyButton.isHidden = false
        placeFooterActions(in: footer)
    }

    func placeFooterActions() {
        guard let row,
              RowGeometry.shape(of: row.item.kind) == .document,
              let footer = row.geometry.footer else { return }

        placeFooterActions(in: footer.offsetBy(dx: drift(of: row), dy: 0))
    }

    private func placeFooterActions(in footer: CGRect) {
        let side = RowGeometry.footerActionHeight
        let y    = footer.midY - side / 2
        footerCopyButton?.frame = CGRect(
            x     : footer.minX,
            y     : y,
            width : side,
            height: side
        )
        footerReplyButton?.frame = CGRect(
            x     : footer.minX + side + RowGeometry.footerActionSpacing,
            y     : y,
            width : side,
            height: side
        )
    }

    func showFooterCopied() {
        guard let button = footerCopyButton else { return }

        setFooterCopyIcon(on: button, copied: true)
        footerCopyReset?.cancel()
        footerCopyReset = Task { [weak self, weak button] in
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            guard let self, let button else { return }

            self.setFooterCopyIcon(on: button, copied: false)
        }
    }

    private func setFooterCopyIcon(
        on button: NSButton,
        copied   : Bool
    ) {
        button.image = Self.footerCopySymbol(copied: copied)
        guard !MotionPreferences.reducesMotion, let layer = button.layer else { return }

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.25
        fade.toValue   = 1
        fade.duration  = 0.16
        layer.add(fade, forKey: "copyFeedback")
    }

    private func makeFooterButton(
        symbolName: String,
        toolTip   : String,
        action    : Selector
    ) -> NSButton {
        let button = HoverIconButton(frame: .zero)
        button.image               = NSImage(systemSymbolName: symbolName, accessibilityDescription: toolTip)
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .regular)
        button.contentTintColor    = .secondaryLabelColor
        button.isBordered          = false
        button.imagePosition       = .imageOnly
        button.toolTip             = toolTip
        button.target              = self
        button.action              = action
        button.wantsLayer          = true
        button.layer?.cornerRadius = 5
        button.layer?.cornerCurve  = .continuous
        button.setAccessibilityLabel(toolTip)
        addSubview(button)
        return button
    }

    private static func footerCopySymbol(copied: Bool) -> NSImage {
        let name = copied ? "checkmark" : "doc.on.doc"
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
    }

    @objc
    private func footerCopyPressed() {
        onCopyMessage?()
        showFooterCopied()
    }

    @objc
    private func footerReplyPressed() {
        onReply?()
    }
}
#endif
