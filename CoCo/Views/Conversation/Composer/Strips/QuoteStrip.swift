#if os(macOS)
import SwiftUI

/// QuoteStrip displays the message being replied to above the composer box, with jump-to-message
/// and remove actions.
struct QuoteStrip: View {

    let title      : String
    let text       : String
    let hidesText  : Bool
    let onTextFrame: (CGRect) -> Void
    let onRemove   : () -> Void
    var onOpen     : (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            VStack(
                alignment: .leading,
                spacing  : 1
            ) {
                Text(title)
                    .font(
                        .system(
                            size  : 12,
                            weight: .medium
                        )
                    )

                Text(text)
                    .font(QueueStrip.font)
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
                        onOpen,
                        help: "Show the message you’re replying to."
                    )
            }
            .frame(
                maxWidth : .infinity,
                alignment: .leading
            )

            Button(
                "Remove Quote",
                systemImage: "xmark",
                action     : onRemove
            )
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Don’t reply to this message.")
        }
        .modifier(ComposerTab())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title): \(text)")
    }
}
#endif
