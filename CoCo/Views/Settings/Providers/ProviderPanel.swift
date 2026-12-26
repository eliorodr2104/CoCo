#if os(macOS)
import SwiftUI

/// A surface set into a card, on the ground of the pane, with room around what is in it.
struct ProviderPanel: ViewModifier {

    /// Nil for one that asks for no more notice than the others.
    let tint: Color?

    @Environment(\.cocoTheme)
    private var theme

    func body(content: Content) -> some View {
        let shape = CoCoRadii.shape(CoCoRadii.control)

        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((tint ?? .clear).opacity(0.07), in: shape)
            .background(Color(theme.groundColorName), in: shape)
            .overlay {
                shape
                    .strokeBorder((tint ?? .primary).opacity(tint == nil ? SettingsInk.hairline : 0.4))
                    .allowsHitTesting(false)
            }
    }
}

extension View {

    func providerPanel(tint: Color? = nil) -> some View {
        modifier(ProviderPanel(tint: tint))
    }
}
#endif
