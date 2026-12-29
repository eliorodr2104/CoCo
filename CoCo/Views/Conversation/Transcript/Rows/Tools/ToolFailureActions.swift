#if os(macOS)
import AppKit

/// The last band of a failure's box, under what went wrong: copy what it said at its start, ask the agent at its
/// end.
@MainActor
final class ToolFailureActions: NSView {

    private static let height: CGFloat = 24
    private static let inset : CGFloat = 7

    var onAction: ((RowAction) -> Void)?

    private var buttons: [(action: RowAction, button: ActionPill)] = []

    override var isFlipped: Bool { true }

    /// `isTaken` says that the message being written has the failure already, which is not asked about twice.
    func show(
        _ actions: [RowAction],
        isTaken  : Bool,
        accent   : NSColor
    ) {
        if buttons.map(\.action) != actions {
            buttons.forEach { $0.button.removeFromSuperview() }
            buttons = actions.enumerated().map { index, action in
                let button = ActionPill(frame: .zero)
                button.tag    = index
                button.target = self
                button.action = #selector(pressed(_:))
                addSubview(button)
                return (action, button)
            }
        }
        for (action, button) in buttons {
            button.symbolName = isTaken && action.asks ? "checkmark" : action.symbolName
            button.symbolSize = 10.5
            guard action.asks else {
                button.label = "Copy error"
                continue
            }
            button.label     = isTaken ? "In your message" : "Ask to fix"
            button.isFilled  = !isTaken
            button.tint      = isTaken ? nil : accent
            button.isEnabled = !isTaken
            button.toolTip   = isTaken ? nil : "Put it in your message, for the agent to look into. Nothing is sent until you do."
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        for (action, button) in buttons {
            let width = button.naturalWidth
            button.frame = CGRect(
                x     : action.asks ? bounds.width - Self.inset - width : Self.inset - 4,
                y     : ((bounds.height - Self.height) / 2).rounded(),
                width : width,
                height: Self.height
            )
        }
    }

    /// Has the button that copies say that it did.
    func showCopied() {
        buttons.first { !$0.action.asks }?.button.setCopied(true)
        needsLayout = true
    }

    func focus(_ action: RowAction?) {
        for (own, button) in buttons { button.isOutlined = own == action }
    }

    func reset() {
        buttons.forEach { $0.button.setCopied(false) }
        needsLayout = true
    }

    @objc private func pressed(_ sender: NSButton) {
        guard buttons.indices.contains(sender.tag) else { return }

        onAction?(buttons[sender.tag].action)
    }
}

private extension RowAction {

    var asks: Bool {
        if case .askToFix = self { true } else { false }
    }
}
#endif
