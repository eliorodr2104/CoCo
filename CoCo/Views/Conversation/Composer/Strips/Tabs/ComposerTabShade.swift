#if os(macOS)
import SwiftUI

/// Uncovers a list above the composer from its top, frame by frame, so the glass can follow its height.
struct ComposerTabShade: ViewModifier, Animatable {

    nonisolated static let visibleRows = 5

    var height: CGFloat

    nonisolated var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }

    nonisolated static func height(
        of count  : Int,
        isExpanded: Bool
    ) -> CGFloat {
        CGFloat(isExpanded ? min(count, visibleRows) : min(count, 1)) * ComposerTab.height
    }

    func body(content: Content) -> some View {
        content
            .frame(height: max(height, 0), alignment: .top)
            .clipped()
    }
}
#endif
