#if os(macOS)
import SwiftUI

/// NarrowStripHeight accumulates the height of strips narrower than `ComposerBox` so its top corners stay round.
struct NarrowStripHeight: PreferenceKey {

    static let defaultValue: CGFloat = 0

    static func reduce(
        value    : inout CGFloat,
        nextValue: () -> CGFloat
    ) {
        value += nextValue()
    }
}
#endif
