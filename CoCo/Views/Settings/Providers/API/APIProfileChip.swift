#if os(macOS)
import SwiftUI

/// One of the servers there can be: its name and how it stands. Where it is, the tooltip tells.
struct APIProfileChip: View {

    let store     : CLIProxyStore
    let isSelected: Bool
    let frame     : Namespace.ID
    let action    : () -> Void

    @State
    private var isHovered = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let shape = CoCoRadii.shape(CoCoRadii.control)
        let badge = store.badge

        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    // The symbols are not all as wide: each fits the same box, over the start of the name.
                    ProviderIcon(provider: store.kind.provider, size: 18, weight: .medium, showsBadge: false, isResizable: true)
                        .frame(width: 18, height: 18)
                        .foregroundStyle(isSelected ? .primary : SettingsInk.quiet)
                    Spacer(minLength: 4)
                    if store.isLoaded {
                        Image(systemName: badge.symbol)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(badge.color.map { SettingsInk.word($0, in: colorScheme, on: theme) } ?? SettingsInk.quiet)
                    } else {
                        ProviderShimmer(width: 12, height: 12)
                    }
                }
                .frame(height: 18)
                Text(store.kind.title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(isSelected ? 0 : isHovered ? SettingsInk.hover : SettingsInk.field), in: shape)
            .overlay {
                if isSelected {
                    shape
                        .fill(.tint.opacity(0.08))
                        .strokeBorder(.tint, lineWidth: 1.5)
                        .matchedGeometryEffect(id: "chosen", in: frame)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(SteadyButtonStyle())
        .focusable(false)
        .onHover { isHovered = $0 }
        .help([badge.title, store.configuration.endpoint?.origin].compactMap(\.self).joined(separator: "\n"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(store.kind.title), \(badge.title)")
        .accessibilityValue(store.configuration.endpoint?.origin ?? "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
    }
}
#endif
