#if os(macOS)
import SwiftUI

/// A `StatusPill` on a `ProviderPanel`, which is lighter than the grounds a pill is made for.
struct ProviderPanelPill: View {

    static let tint = 0.14

    let title: String
    var color = Color.secondary

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        StatusPill(title: title, color: ProviderSurface.word(color, in: colorScheme, on: theme, tint: Self.tint))
    }
}
#endif
