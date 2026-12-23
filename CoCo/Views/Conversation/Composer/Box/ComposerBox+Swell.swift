#if os(macOS)
import SwiftUI

extension EnvironmentValues {

    /// Points the composer box's glass bulges past its edges, without moving its content. The
    /// scroll pill animates it briefly so the composer swells as it swallows the pill's drop.
    @Entry
    var composerSwell: CGFloat = 0
}
#endif
