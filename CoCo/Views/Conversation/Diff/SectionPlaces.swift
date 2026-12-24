#if os(macOS)
import SwiftUI

/// Where each of `SectionWords`' words is, for a line that goes from one to another.
struct SectionPlaces: PreferenceKey {

    static var defaultValue: [AnyHashable: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [AnyHashable: Anchor<CGRect>], nextValue: () -> [AnyHashable: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}
#endif
