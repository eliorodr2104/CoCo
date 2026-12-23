#if os(macOS)
import SwiftUI

/// One waiting message: a click on its words edits it, and Send Now and remove are always at hand.
struct OutgoingRow: View {

    let message  : OutgoingMessage
    /// Messages after this one, on the first row alone.
    let others   : Int
    let isOpen   : Bool
    let onToggle : () -> Void
    let onSendNow: () -> Void
    let onDrop   : () -> Void
    let onEdit   : () -> Void

    var body: some View {
        HStack(spacing: 10) {
            OutgoingLabel(message: message)
                .contentShape(Rectangle())
                .onTapGesture(perform: onEdit)
                .help(
                    message.isSteered
                        ? "Goes as soon as the answer ends, before the queue. Click to edit."
                        : "Goes when the turn ends. Click to edit."
                )
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, onEdit)
                .accessibilityHint("Edits this message")

            if others > 0 {
                more
            }

            Button("Send Now", action: onSendNow)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                // An accent as text falls below 4.5:1 on the glass.
                .tint(.primary)
                .fixedSize()
                .help("Stop the turn and send this message now.")

            ComposerTabCloseButton(title: "Remove Message", help: "Remove this message.", action: onDrop)
        }
    }

    private var more: some View {
        Button(action: onToggle) {
            HStack(spacing: 4) {
                Text("+\(others)")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .contentTransition(.numericText())
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .padding(.horizontal, 6)
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(ComposerBox.quietLabel))
        .fixedSize()
        .help(isOpen ? "Show only the next message." : "Show all waiting messages.")
        .accessibilityLabel(isOpen ? "Show only the next message" : "Show \(others) more waiting messages")
    }
}
#endif
