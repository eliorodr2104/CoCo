import SwiftUI

/// Neutral marker for how a provider is connected, replacing text stamped over its logo.
struct ProviderTierBadge: View {

    nonisolated enum Tier: Sendable, CaseIterable {
        case acp
        case cli
        case apiKey
        case local

        var title: String {
            switch self {
            case .acp:    "ACP"
            case .cli:    "CLI"
            case .apiKey: "API key"
            case .local:  "Local"
            }
        }

        var symbolName: String {
            switch self {
            case .acp:    "point.3.connected.trianglepath.dotted"
            case .cli:    "terminal"
            case .apiKey: "key"
            case .local:  "server.rack"
            }
        }
    }

    nonisolated enum Style: Sendable {
        /// Capsule with glyph and name, for rows.
        case inline
        /// Glyph in a small disc, for a logo's corner.
        case corner
    }

    @Environment(\.cocoTheme)
    private var theme

    let tier : Tier
    var style: Style = .inline

    var body: some View {
        Group {
            switch style {
            case .inline:
                HStack(spacing: 3) {
                    Image(systemName: tier.symbolName)
                        .imageScale(.small)
                    Text(tier.title)
                }
                .font(.caption2.weight(.medium))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.06), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                }
            case .corner:
                Image(systemName: tier.symbolName)
                    .font(.system(size: 7, weight: .bold))
                    .frame(width: 13, height: 13)
                    .background(Color(theme.surfaceColorName), in: Circle())
                    .overlay {
                        Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                    }
            }
        }
        .foregroundStyle(Color.primary.opacity(0.75))
        .help("Connects via \(tier.title)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Connects via \(tier.title)")
    }
}

#Preview("Provider Tier Badge · Dark") {
    VStack(alignment: .leading, spacing: 10) {
        ForEach(ProviderTierBadge.Tier.allCases, id: \.self) { tier in
            HStack(spacing: 14) {
                Image(systemName: "sparkle")
                    .font(.system(size: 22))
                    .frame(width: 30, height: 30)
                    .overlay(alignment: .bottomTrailing) {
                        ProviderTierBadge(tier: tier, style: .corner)
                    }
                ProviderTierBadge(tier: tier)
            }
        }
    }
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Provider Tier Badge · Light") {
    VStack(alignment: .leading, spacing: 10) {
        ForEach(ProviderTierBadge.Tier.allCases, id: \.self) { tier in
            HStack(spacing: 14) {
                Image(systemName: "sparkle")
                    .font(.system(size: 22))
                    .frame(width: 30, height: 30)
                    .overlay(alignment: .bottomTrailing) {
                        ProviderTierBadge(tier: tier, style: .corner)
                    }
                ProviderTierBadge(tier: tier)
            }
        }
    }
    .padding()
    .preferredColorScheme(.light)
}
