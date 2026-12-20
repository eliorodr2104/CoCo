#if os(macOS)
import SwiftUI

extension EnvironmentValues {

    /// Points the composer box's glass bulges past its edges, without moving its content. A popup
    /// animates it briefly so the composer swells as it swallows the popup's drop.
    @Entry
    var composerSwell: CGFloat = 0
}
#endif
