#if os(macOS)
import SwiftUI

/// What the composer's glass opens into: which browser it is, the control it belongs to and its content.
struct ComposerPanel: Identifiable {

    enum ID: Hashable, Sendable {

        case projects
        case models
        case permissions
        case commands
    }

    let id: ID
    /// The control it rises from, in window space.
    let anchor: CGRect
    /// Whether a point is on a control that opens, closes or swaps panels itself, so that a click there
    /// is not an outside click.
    let isOnControl: (CGPoint) -> Bool
    let close      : () -> Void
    /// The content for the room there is above the composer.
    let content    : (CGSize) -> AnyView
}
#endif
