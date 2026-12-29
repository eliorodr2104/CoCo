#if os(macOS)
import CoreGraphics

/// Where a card's view is in the window, for what comes in global space. Nobody is drawn again when it changes.
final class CardCorner {

    var corner = CGPoint.zero
}
#endif
