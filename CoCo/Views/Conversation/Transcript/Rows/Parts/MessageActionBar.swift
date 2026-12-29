#if os(macOS)
import AppKit

/// What can be done with a message, in a row of small icons that comes with the pointer or the keyboard.
@MainActor
final class MessageActionBar: NSView {

    private static let gap: CGFloat = 2

    var onAction: ((RowAction) -> Void)?

    /// Whether it grows from its trailing end, as under the person's message.
    var growsLeft = false

    private let buttons: [(action: RowAction, button: ActionPill)]

    init() {
        buttons = RowAction.message.map { action in
            let button = ActionPill(frame: .zero)
            button.symbolName = action.symbolName
            button.symbolSize = 11
            button.showsTitle = false
            button.toolTip    = switch action {
            case .copyMessage: "Copy message"
            case .reply:       "Reply"
            case .replay:      "Ask again"
            default:           "Fork: go on from here in a new chat"
            }
            return (action, button)
        }
        super.init(frame: .zero)
        wantsLayer = true
        for (index, (_, button)) in buttons.enumerated() {
            button.tag    = index
            button.target = self
            button.action = #selector(pressed(_:))
            addSubview(button)
        }
        // The row's own actions speak for it to VoiceOver.
        setAccessibilityElement(false)
        arrange()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    func button(for action: RowAction) -> ActionPill? {
        buttons.first { $0.action == action }?.button
    }

    func focus(_ action: RowAction?) {
        for (own, button) in buttons { button.isOutlined = own == action }
    }

    func reset() {
        guard buttons.contains(where: \.button.isCopied) else { return }

        buttons.forEach { $0.button.setCopied(false) }
        arrange()
    }

    /// Gives each button its place. The one that copied has a word more, and the others make room.
    func arrange() {
        var x: CGFloat = 0
        for (_, button) in buttons {
            button.showsTitle = button.isCopied
            button.frame = CGRect(x: x, y: 0, width: button.naturalWidth, height: RowGeometry.footerActionHeight)
            x = button.frame.maxX + Self.gap
        }
        let width = x - Self.gap
        if growsLeft { frame.origin.x = frame.maxX - width }
        setFrameSize(CGSize(width: width, height: RowGeometry.footerActionHeight))
    }

    @objc private func pressed(_ sender: NSButton) {
        onAction?(buttons[sender.tag].action)
    }
}
#endif
