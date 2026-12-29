#if os(macOS)
import SwiftUI

/// The ground of what is read as code inside a `ProviderPanel`.
struct ProviderWell: ViewModifier {

    @Environment(\.colorScheme)
    private var colorScheme

    func body(content: Content) -> some View {
        let shape = CoCoRadii.shape(CoCoRadii.control)

        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ProviderSurface.well(in: colorScheme), in: shape)
            .overlay {
                shape
                    .strokeBorder(Color.primary.opacity(ProviderSurface.hairline))
                    .allowsHitTesting(false)
            }
    }
}

extension View {

    func providerWell() -> some View {
        modifier(ProviderWell())
    }
}
#endif
