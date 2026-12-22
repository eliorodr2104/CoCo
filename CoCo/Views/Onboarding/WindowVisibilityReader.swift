#if os(macOS)
import AppKit
import SwiftUI

/// Reports whether any part of the enclosing window is on screen, so ambient motion can stop
/// while the window is covered, minimized or on another space.
struct WindowVisibilityReader: NSViewRepresentable {

    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> Host {
        Host()
    }

    func updateNSView(
        _ host : Host,
        context: Context
    ) {
        host.onChange = onChange
    }

    final class Host: NSView {

        var onChange: ((Bool) -> Void)?

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if let window {
                NotificationCenter.default.removeObserver(
                    self,
                    name  : NSWindow.didChangeOcclusionStateNotification,
                    object: window
                )
            }
            if let newWindow {
                NotificationCenter.default.addObserver(
                    self,
                    selector: #selector(occlusionDidChange),
                    name    : NSWindow.didChangeOcclusionStateNotification,
                    object  : newWindow
                )
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        @objc
        private func occlusionDidChange() {
            guard let window else { return }
            onChange?(window.occlusionState.contains(.visible))
        }
    }
}
#endif
