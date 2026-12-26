#if os(macOS)
import SwiftUI

/// A `ProviderBadge` in a capsule: its dot and its words.
struct ProviderBadgeView: View {

    static let height: CGFloat = 20

    private static let tint = 0.14

    let badge: ProviderBadge

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 6) {
            if badge == .checking {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 8, height: 8)
                    .transition(.opacity)
            } else {
                SettingsStatusDot(color: badge.color)
                    .transition(.opacity)
            }
            Text(badge.title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(badge.color?.legible(in: colorScheme, on: theme, tint: Self.tint) ?? SettingsInk.quiet)
                .contentTransition(.opacity)
                .fixedSize()
        }
        .padding(.leading, 7)
        .padding(.trailing, 9)
        .frame(height: Self.height)
        .background((badge.color ?? .primary).opacity(badge.color == nil ? SettingsInk.track : Self.tint), in: Capsule())
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: badge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badge.title)
    }
}

#Preview("Badges · Dark") {
    VStack(alignment: .leading, spacing: 8) {
        ForEach(ProviderBadge.allCases, id: \.self) { ProviderBadgeView(badge: $0) }
    }
    .padding(24)
    .preferredColorScheme(.dark)
}
#endif
