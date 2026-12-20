#if os(macOS)
import SwiftUI

/// ComposerPopupFrame draws the inverted-L scaffold behind the model popover's search bar and provider rail.
nonisolated struct ComposerPopupFrame: Shape {

    let band       : CGFloat
    let rail       : CGFloat
    let innerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        guard rect.width > rail, rect.height > band else {
            return Path(rect)
        }

        let cut = UnevenRoundedRectangle(
            topLeadingRadius: innerRadius,
            style           : .continuous
        )
        .path(
            in: CGRect(
                x     : rect.minX + rail,
                y     : rect.minY + band,
                width : max(rect.width - rail + innerRadius, 0),
                height: max(rect.height - band + innerRadius, 0)
            )
        )
        return Path(rect).subtracting(cut)
    }
}
#endif
