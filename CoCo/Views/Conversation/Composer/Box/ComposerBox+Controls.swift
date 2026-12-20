#if os(macOS)
import SwiftUI

extension ComposerBox {

    /// Controls holds the optional views injected into the composer box's row and attachment shelf.
    struct Controls {

        var mode       : AnyView?
        var connectors : AnyView?
        var model      : AnyView?
        var attachments: AnyView?

        init(
            mode       : AnyView? = nil,
            connectors : AnyView? = nil,
            model      : AnyView? = nil,
            attachments: AnyView? = nil
        ) {
            self.mode        = mode
            self.connectors  = connectors
            self.model       = model
            self.attachments = attachments
        }
    }
}

extension ComposerBar {

    /// Returns a copy of the bar configured with `controls` inside its rounded box.
    func boxed(_ controls: ComposerBox.Controls) -> ComposerBar {
        var copy         = self
        copy.boxControls = controls
        return copy
    }
}
#endif
