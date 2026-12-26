#if os(macOS)
import AppKit

/// A place a terminal can be shown in. The session has one view and any number of these can ask for it: the last one to
/// `host` it has it, and the shell goes on as if nothing happened.
final class TerminalHostContainerView: NSView {

    private(set) var session: (any TerminalSessionProtocol)?
    private weak var hosted : NSView?

    /// Takes the session's view from wherever it is, or gives the current one back with `nil`. Asked again for the
    /// session it already has, it does nothing, so a host being updated on its way out does not take the view back.
    func host(_ session: (any TerminalSessionProtocol)?) {
        guard session?.id != self.session?.id else { return }

        // Another container may have taken it since, and keeps it.
        if let hosted, hosted.superview === self {
            self.session?.detachHostView()
        }
        self.session = session
        hosted       = session?.attachHostView()
        if let hosted {
            addSubview(hosted)
            fit()
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        fit()
    }

    /// Not before there is room: the terminal wraps its whole scrollback anew for each width.
    private func fit() {
        guard let hosted, hosted.superview === self, bounds.width >= 1, bounds.height >= 1, hosted.frame != bounds else {
            return
        }
        hosted.frame = bounds
    }
}
#endif
