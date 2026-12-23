#if os(macOS)
import SwiftUI

/// The message being replied to, on the row next to the field, with jump-to-message and remove actions.
struct QuoteStrip: View {

    let title   : String
    let text    : String
    let onRemove: () -> Void
    var onOpen  : (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "quote.opening")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(ComposerBox.quietLabel))
                    .frame(width: 14)

                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize()

                Text(text)
                    .font(ComposerTab.font)
                    .foregroundStyle(Color(ComposerBox.quietLabel))
                    .truncationMode(.tail)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .stripAction(
                onOpen,
                help: "Show the message you’re replying to."
            )

            ComposerTabCloseButton(title: "Remove Quote", help: "Don’t reply to this message.", action: onRemove)
        }
        .modifier(ComposerTab())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title): \(text)")
    }
}
#endif
