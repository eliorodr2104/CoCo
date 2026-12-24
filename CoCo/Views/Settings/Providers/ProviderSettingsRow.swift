#if os(macOS)
import SwiftUI

/// A provider: how it connects, whether it can be used, and the way to the rest of it.
struct ProviderSettingsRow: View {

    /// Where the words start, for the detail to start there too.
    static let column: CGFloat = SettingsRowMetrics.inset + 20 + 12

    let result      : ProviderDiscoveryResult
    let state       : String
    let availability: ProviderAvailability
    let isOpen      : Bool
    let action      : () -> Void

    @State
    private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ProviderIcon(provider: result.provider, size: 18, showsBadge: false)
                    .frame(width: 20)
                    .accessibilityHidden(true)

                HStack(spacing: 8) {
                    Text(result.provider.title)
                        .font(.system(size: 13, weight: isOpen ? .semibold : .regular))
                    StatusPill(title: ProviderAvailability.bridgeBadge(for: result.provider, bridge: result.bridge))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Once open, it is said under it.
                if !isOpen {
                    HStack(spacing: 7) {
                        Text(state)
                            .font(.system(size: 12))
                            .foregroundStyle(SettingsInk.quiet)
                        ProviderStateDot(availability: availability)
                    }
                    .transition(.opacity)
                }

                SettingsChevron(isOpen: isOpen)
            }
            .padding(.horizontal, SettingsRowMetrics.inset)
            .frame(height: SettingsRowMetrics.minHeight)
            .background(Color.primary.opacity(isHovered ? SettingsInk.selected / 2 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(SteadyButtonStyle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}
#endif
