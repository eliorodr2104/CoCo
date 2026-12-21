#if os(macOS)
import SwiftUI

/// ProviderIcon renders a provider's brand logo from Assets.xcassets when available, honoring each
/// asset's template rendering intent (original color or adaptive monochrome), and falling back to
/// its SF Symbol. API-tier providers that share a logo display a small overhanging badge, which
/// never moves the logo off its center.
struct ProviderIcon: View {

    let provider: ModelProvider
    let size    : CGFloat
    var weight  : Font.Weight = .regular
    /// Off where a neighboring label already names how the provider connects.
    var showsBadge: Bool = true
    /// Fills the frame it is offered instead of `size`, so `matchedGeometryEffect` can scale it.
    var isResizable: Bool = false

    @Environment(\.colorScheme)
    private var colorScheme

    /// Halo separating the badge from the logo under it: the opposite of the text color.
    private var haloColor: Color {
        colorScheme == .dark ? .black : .white
    }

    private var badge: String? {
        showsBadge ? provider.badgeText : nil
    }

    var body: some View {
        icon
            .overlay {
                if let badge {
                    GeometryReader { proxy in
                        badgeLabel(
                            badge,
                            side: proxy.size.width
                        )
                        .frame(
                            width    : proxy.size.width,
                            height   : proxy.size.height,
                            alignment: .bottomTrailing
                        )
                    }
                }
            }
    }

    private func badgeLabel(
        _ text: String,
        side  : CGFloat
    ) -> some View {
        Text(text)
            .font(
                .system(
                    // Tracks small logos, then grows slowly so a large logo keeps a small badge.
                    size  : max(6, min(side * 0.42, 8 + side * 0.06)),
                    weight: .heavy,
                    design: .rounded
                )
            )
            .foregroundStyle(.primary)
            .shadow(
                color : haloColor.opacity(0.85),
                radius: 1.5,
                x     : 0,
                y     : 0.5
            )
            .shadow(
                color : haloColor.opacity(0.65),
                radius: 0.5,
                x     : 0,
                y     : 0
            )
            .fixedSize()
            .offset(
                x: side * 0.24,
                y: side * 0.16
            )
    }

    @ViewBuilder
    private var icon: some View {
        if isResizable {
            Color.clear
                .overlay {
                    if let assetName = provider.assetName {
                        Image(assetName)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        Image(systemName: provider.symbolName)
                            .resizable()
                            .fontWeight(weight)
                            .aspectRatio(contentMode: .fit)
                            // A resizable symbol fills its box, unlike a logo with built-in margins.
                            .scaleEffect(0.86)
                    }
                }
        } else if let assetName = provider.assetName {
            Image(assetName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(
                    width : size,
                    height: size
                )
        } else {
            Image(systemName: provider.symbolName)
                .font(
                    .system(
                        size  : size,
                        weight: weight
                    )
                )
                .frame(
                    width : size,
                    height: size
                )
        }
    }
}
#endif
