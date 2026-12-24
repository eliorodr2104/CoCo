#if os(macOS)
import AppKit
import SwiftUI

/// Has the window's title at the leading end with the tools beside it. The `Settings` scene puts them under a centred
/// title, and takes no notice of `windowToolbarStyle`.
struct SettingsToolbarStyle: NSViewRepresentable {

    func makeNSView(context: Context) -> NSView {
        Hook()
    }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class Hook: NSView {

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.toolbarStyle = .unified
        }
    }
}
#endif
