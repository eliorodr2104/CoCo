#if os(macOS)
import SwiftUI

/// A quiet icon that takes a press on more than its own few points.
struct GlyphButton: View {

    let symbol: String
    let label : String
    let help  : String
    /// On a round ground of its own, with more to press, where others are beside it.
    var isRound = false
    let action: () -> Void

    @State
    private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: isRound ? 11.5 : 10, weight: isRound ? .medium : .semibold))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .frame(width: isRound ? 28 : 24, height: isRound ? 28 : 24)
                .background(Color.primary.opacity(isRound ? (isHovered ? 0.12 : 0.06) : 0), in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(label)
    }
}
#endif
