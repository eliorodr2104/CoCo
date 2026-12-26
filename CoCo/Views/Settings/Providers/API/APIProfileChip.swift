#if os(macOS)
import SwiftUI

/// One of the servers there can be: its name, its address or what it waits for, and its dot.
struct APIProfileChip: View {

    let store     : CLIProxyStore
    let isSelected: Bool
    let frame     : Namespace.ID
    let action    : () -> Void

    @State
    private var isHovered = false

    var body: some View {
        let shape = CoCoRadii.shape(CoCoRadii.control)
        let badge = store.badge

        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    // The symbols are not all as wide: each fits the same box, over the start of the name.
                    ProviderIcon(provider: store.kind.provider, size: 17, weight: .medium, showsBadge: false, isResizable: true)
                        .frame(width: 17, height: 17)
                        .foregroundStyle(isSelected ? .primary : SettingsInk.quiet)
                    Spacer(minLength: 4)
                    SettingsStatusDot(color: badge.color)
                }
                .frame(height: 18)
                Text(store.kind.title)
                    .font(.system(size: 12, weight: .medium))
                Group {
                    if store.isLoaded {
                        Text(place(badge))
                    } else {
                        ProviderShimmer(width: 72, height: 9)
                    }
                }
                .font(.system(size: 10.5))
                .foregroundStyle(SettingsInk.quiet)
                .truncationMode(.middle)
                .frame(height: 13)
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(store.kind.title), \(badge.title)")
        .accessibilityValue(store.configuration.endpoint?.origin ?? "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
    }

    /// Where it is, unless there is something to do about it first.
    private func place(_ badge: ProviderBadge) -> String {
        switch badge {
        case .ready, .on, .checking:
            guard let url = store.configuration.endpoint?.baseURL, let host = url.host() else { return badge.title }

            return url.port.map { "\(host):\($0)" } ?? host
        default:
            return badge.title
        }
    }
}
#endif
