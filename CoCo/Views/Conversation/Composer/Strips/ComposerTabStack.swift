#if os(macOS)
import SwiftUI

/// The one rounded tab that every strip above the composer lies in, tucked under the box's top edge.
/// It grows and shrinks with the strips that slide in and out of it.
struct ComposerTabStack: ViewModifier {

    @Environment(\.cocoTheme)
    private var theme

    func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius    : ComposerBox.cornerRadius,
            bottomLeadingRadius : 0,
            bottomTrailingRadius: 0,
            topTrailingRadius   : ComposerBox.cornerRadius,
            style               : .continuous
        )

        content
            .background {
                GeometryReader { proxy in
                    if proxy.size.height > 1 {
                        shape
                            .fill(Color(theme.surfaceColorName))
                            .strokeBorder(Color.primary.opacity(0.10))
                            .padding(.horizontal, ComposerTab.inset)
                            .padding(.bottom, -ComposerTab.tuck)
                    }
                }
            }
    }
}
#endif
