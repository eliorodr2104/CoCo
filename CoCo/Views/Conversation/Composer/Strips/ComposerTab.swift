#if os(macOS)
import SwiftUI

/// One strip above the composer: its paddings and the hairline that parts it from what is below.
/// `ComposerTabStack` draws the tab all strips share.
struct ComposerTab: ViewModifier {

    static let sideRoom: CGFloat = 12
    static let tuck    : CGFloat = 2
    /// How far in from the strip's own width the tab stands.
    static let inset   : CGFloat = sideRoom + ComposerBox.stripInset

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, ComposerBox.stripInset)
            .padding(.vertical, 9)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.primary.opacity(0.07))
                    .frame(height: 1)
            }
            .padding(.horizontal, Self.inset)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key  : NarrowStripHeight.self,
                        value: proxy.size.height
                    )
                }
            }
    }
}

extension View {

    /// Wraps a strip line in a full-width plain button when `action` is provided.
    @ViewBuilder
    func stripAction(
        _ action: (() -> Void)?,
        help    : String
    ) -> some View {
        if let action {
            Button(action: action) {
                self
                    .frame(
                        maxWidth : .infinity,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(help)
        } else {
            self
        }
    }
}
#endif
