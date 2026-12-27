#if os(macOS)
import SwiftUI

/// A surface set into a card, a tone above it, with room around what is in it.
struct ProviderPanel: ViewModifier {

    /// Nil for one that asks for no more notice than the others.
    let tint: Color?

    @Environment(\.colorScheme)
    private var colorScheme

    func body(content: Content) -> some View {
        let shape = CoCoRadii.shape(CoCoRadii.control)

        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((tint ?? .clear).opacity(ProviderSurface.tint), in: shape)
            .background(ProviderSurface.panel(in: colorScheme), in: shape)
            .overlay {
                shape
                    .strokeBorder((tint ?? .primary).opacity(tint == nil ? ProviderSurface.hairline : ProviderSurface.tintHairline))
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
