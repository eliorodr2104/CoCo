#if os(macOS)
import AppKit
import SwiftUI

/// Tells when the window it is in stops being the one in use: another window or another app is, or it was closed.
struct WindowLeaveReader: NSViewRepresentable {

    let onLeave: () -> Void

    func makeNSView(context: Context) -> NSView {
        Reader()
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view as? Reader)?.onLeave = onLeave
    }

    private final class Reader: NSView {

        var onLeave: () -> Void = {}

        override func viewWillMove(toWindow next: NSWindow?) {
            super.viewWillMove(toWindow: next)
            let center = NotificationCenter.default
            center.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
            guard let next else { return }

            center.addObserver(self, selector: #selector(noteLeave), name: NSWindow.didResignKeyNotification, object: next)
        }

        @objc
        private func noteLeave() {
            onLeave()
        }
    }
}
#endif
