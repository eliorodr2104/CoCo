#if os(macOS)
import SwiftUI

/// How many rows a list above the composer keeps back, and the way to show or hide them.
struct ComposerTabMore: View {

    let count : Int
    let isOpen: Bool
    /// What the rows are, as in "waiting messages".
    let rows  : String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text("+\(count)")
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
        .help(isOpen ? "Show only one of the \(rows)." : "Show all \(rows).")
        .accessibilityLabel(isOpen ? "Show only one of the \(rows)" : "Show \(count) more \(rows)")
    }
}
#endif
