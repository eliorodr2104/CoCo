#if os(macOS)
import SwiftUI

/// Shows a session's terminal. Showing it does not start it: `startIfNeeded()` does.
struct TerminalHostView: NSViewRepresentable {

    let session: any TerminalSessionProtocol

    func makeNSView(context: Context) -> TerminalHostContainerView {
        TerminalHostContainerView()
    }

    func updateNSView(
        _ container: TerminalHostContainerView,
        context    : Context
    ) {
        container.host(session)
    }

    static func dismantleNSView(
        _ container: TerminalHostContainerView,
        coordinator: ()
    ) {
        container.host(nil)
    }
}
#endif
