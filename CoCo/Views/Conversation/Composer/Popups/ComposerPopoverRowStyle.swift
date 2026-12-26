#if os(macOS)
import SwiftUI

/// A row of a short list in the composer's glass: lit under the pointer, and where the arrow keys are.
struct ComposerPopoverRowStyle: ButtonStyle {

    /// Between the rows and the edge of the glass.
    static let inset: CGFloat = 6

    /// Rows nest in the panel's own corners.
    static let shape = CoCoRadii.shape(
        CoCoRadii.concentric(outer: ComposerBox.cornerRadius, padding: inset)
    )

    let isHighlighted: Bool

    @State
    private var isHovered: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                .secondary.opacity(
                    configuration.isPressed ? 0.32 : (isHovered || isHighlighted ? 0.22 : 0)
                ),
                in: Self.shape
            )
            .onHover { hovering in
                isHovered = hovering
            }
    }
}
#endif
