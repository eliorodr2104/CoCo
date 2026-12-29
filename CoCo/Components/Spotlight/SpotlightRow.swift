#if os(macOS)
import SwiftUI

/// One of the things a `SpotlightPalette` offers. All of the line is a button.
struct SpotlightRow: View {

    static let height       : CGFloat = 38
    static let headingHeight: CGFloat = 22

    let item      : SpotlightItem
    /// Whether ↩ is for this one.
    let isSelected: Bool
    let onChoose  : () -> Void

    var body: some View {
        Button(action: onChoose) {
            HStack(spacing: 10) {
                Image(systemName: item.symbolName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color(item.colorName))
                    .frame(width: 22)
                Text(verbatim: item.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .truncationMode(.middle)
                    .layoutPriority(1)
                Text(verbatim: item.detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color(ComposerBox.quietLabel))
                    .truncationMode(.head)
                Spacer(minLength: 0)
                Image(systemName: "return")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(ComposerBox.quietLabel))
                    .opacity(isSelected ? 1 : 0)
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(ComposerPopoverRowStyle(isHighlighted: isSelected))
        .help(item.detail.isEmpty ? item.title : "\(item.detail)/\(item.title)")
        .accessibilityLabel(item.title)
        .accessibilityValue(item.detail)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
#endif
