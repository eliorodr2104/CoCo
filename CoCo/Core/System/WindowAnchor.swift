#if os(macOS)
import AppKit
import SwiftUI

/// Puts `view` behind what it is the background of, so whoever keeps the view can ask it which window
/// that is in. The key window is not an answer: it may be another one, or none at all.
struct WindowAnchor: NSViewRepresentable {

    let view: NSView

    func makeNSView(context: Context) -> NSView {
        view
    }

    func updateNSView(
        _ view : NSView,
        context: Context
    ) {}
}
#endif
