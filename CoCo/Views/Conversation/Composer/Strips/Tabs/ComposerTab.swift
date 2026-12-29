#if os(macOS)
import SwiftUI

/// One row in the shoulder above the composer's box: its height, its paddings and the hairline that parts
/// it from what is below. The glass behind it is the box's own.
struct ComposerTab: ViewModifier {

    nonisolated static let height: CGFloat = 36
    static let font: Font = .system(size: 12.5)

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .frame(height: Self.height)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.primary.opacity(0.09))
                    .frame(height: 1)
            }
            .padding(.horizontal, ComposerBodyShape.shoulderInset)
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
