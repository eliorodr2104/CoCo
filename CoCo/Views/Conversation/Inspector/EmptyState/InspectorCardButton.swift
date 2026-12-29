#if os(macOS)
import SwiftUI

/// One of the cards of an empty `Details`: an icon over a word, all of it to be pressed.
struct InspectorCardButton: View {

    let card  : InspectorCard
    let action: () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: card.symbol)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(Color(theme.accentColorName).legible(in: colorScheme, on: theme))
                    .frame(height: 22)
                    .accessibilityHidden(true)
                Text(card.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .buttonStyle(InspectorCardStyle())
        .help(card.help)
    }
}
#endif
