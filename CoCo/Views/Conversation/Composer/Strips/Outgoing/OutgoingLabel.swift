#if os(macOS)
import SwiftUI

/// What kind of waiting message it is and its first line, on one line.
struct OutgoingLabel: View {

    let message: OutgoingMessage

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: message.isSteered ? "arrow.turn.down.right" : "text.append")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(ComposerBox.quietLabel))
                .frame(width: 14)

            Text(message.title)
                .font(.system(size: 12, weight: .medium))
                .fixedSize()

            if message.quotes > 0 {
                HStack(spacing: 2) {
                    Image(systemName: "quote.opening")
                    if message.quotes > 1 {
                        Text("\(message.quotes)").monospacedDigit()
                    }
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(ComposerBox.quietLabel))
                .fixedSize()
                .accessibilityElement()
                .accessibilityLabel(message.quotes == 1 ? "With a quote" : "With \(message.quotes) quotes")
            }

            Text(message.text)
                .font(ComposerTab.font)
                .foregroundStyle(Color(ComposerBox.quietLabel))
                .truncationMode(.tail)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
