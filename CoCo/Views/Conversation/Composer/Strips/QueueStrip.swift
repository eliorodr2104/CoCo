#if os(macOS)
import SwiftUI

/// QueueStrip displays queued messages waiting for the current turn to end, with paging, edit,
/// send-now, and removal actions.
struct QueueStrip: View {

    static let font: Font = .system(size: 12.5)

    let items      : [String]
    let page       : Int
    let hidesText  : Bool
    let onTextFrame: (CGRect) -> Void
    let onPage     : (Int) -> Void
    let onSendNow  : () -> Void
    let onDrop     : () -> Void
    var onEdit     : (() -> Void)?

    private var shownText: String {
        items.indices.contains(page) ? items[page] : ""
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(
                alignment: .leading,
                spacing  : 2
            ) {
                Text("Queued · sends when the turn ends")
                    .font(.system(size: 12, weight: .medium))

                Text(shownText)
                    .font(Self.font)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .opacity(hidesText ? 0 : 1)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named(BubbleFlight.space))
                    } action: { frame in
                        onTextFrame(frame)
                    }
                    .stripAction(
                        onEdit,
                        help: "Edit this queued message."
                    )
            }
            .frame(
                maxWidth : .infinity,
                alignment: .leading
            )

            if items.count > 1 {
                pager
            }

            Button(
                "Send Now",
                action: onSendNow
            )
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .help("Stop the turn and send this message now.")

            Button(
                "Remove from Queue",
                systemImage: "xmark",
                action     : onDrop
            )
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Remove this message from the queue.")
        }
        .modifier(ComposerTab())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Queued messages")
    }

    private var pager: some View {
        HStack(spacing: 2) {
            Button(
                "Previous Message",
                systemImage: "chevron.left"
            ) {
                onPage((page + items.count - 1) % items.count)
            }

            Text("\(page + 1)/\(items.count)")
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(.secondary)

            Button(
                "Next Message",
                systemImage: "chevron.right"
            ) {
                onPage((page + 1) % items.count)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .controlSize(.small)
    }
}
#endif
