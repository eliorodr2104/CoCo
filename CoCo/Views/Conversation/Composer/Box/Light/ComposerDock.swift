#if os(macOS)
import SwiftUI

/// Grounds the composer with a light translucent bottom fade so scrolling rows remain visible and
/// refract through the Liquid Glass box, and lights it from behind.
struct ComposerDock: ViewModifier {

    let isFocused: Bool

    /// The box in window space, measured by the box itself so strips and popups don't move the light.
    @State
    private var box: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .environment(
                \.composerBoxParts,
                ComposerBox.PartsReport { part, frame in
                    if part == .box {
                        box = frame
                    }
                }
            )
            .padding(.horizontal, 8)
            .padding(.top, ConversationLayout.dockFadeHeight)
            .frame(maxWidth: .infinity)
            .background {
                GeometryReader { proxy in
                    let origin = proxy.frame(in: .global).origin
                    if box.width > 0 {
                        ComposerBacklight(
                            box      : box.offsetBy(
                                dx: -origin.x,
                                dy: ComposerBacklight.reach - origin.y
                            ),
                            isFocused: isFocused
                        )
                        .padding(.top, -ComposerBacklight.reach)
                    }
                }
            }
            .background {
                ComposerDockFade()
            }
    }
}

extension View {

    func composerDock(isFocused: Bool) -> some View {
        modifier(ComposerDock(isFocused: isFocused))
    }
}
#endif
