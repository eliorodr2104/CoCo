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
