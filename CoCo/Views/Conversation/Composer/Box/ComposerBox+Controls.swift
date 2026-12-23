#if os(macOS)
import SwiftUI

extension ComposerBox {

    /// Controls holds the optional views injected into the composer box's row and attachment shelf.
    struct Controls {

        var mode       : AnyView?
        var connectors : AnyView?
        var model      : AnyView?
        var attachments: AnyView?
        /// The browser open out of the box's top edge.
        var panel      : ComposerPanel?
        /// How far the strips on the box are out of it.
        var rise       : CGFloat = 0
        var rim        = ComposerRim()
        /// Attached files are being read, and are not in `attachments` yet.
        var isTakingIn = false
        /// Steered messages the glass took in.
        var steers     : [ComposerSteerIntake] = []
        /// Quotes the glass took in so far.
        var landings   = 0
        /// Takes files and images dropped anywhere on the box.
        var onAttach   : (([AttachmentSource]) -> Void)?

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
