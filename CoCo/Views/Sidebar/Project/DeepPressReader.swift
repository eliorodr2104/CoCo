#if os(macOS)
import AppKit
import SwiftUI

/// Tells of a deep press on what it is behind, and takes nothing from it: clicks, the pointer and the menu go where they
/// went. The trackpad answers a deep press by itself, so no haptic feedback is added.
struct DeepPressReader: NSViewRepresentable {

    let onDeepPress: () -> Void

    func makeNSView(context: Context) -> Reader {
        Reader()
    }

    func updateNSView(_ view: Reader, context: Context) {
        view.onDeepPress = onDeepPress
    }

    static func dismantleNSView(_ view: Reader, coordinator: ()) {
        view.stop()
    }

    final class Reader: NSView {

        var onDeepPress: () -> Void = {}

        private var press  = DeepPress()
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }

            monitor = NSEvent.addLocalMonitorForEvents(matching: .pressure) { [weak self] event in
                if let self, event.window === window {
                    take(stage: event.stage, at: event.locationInWindow)
                }
                return event
            }
        }

        /// `point` is in the window.
        func take(stage: Int, at point: NSPoint) {
            if press.reaches(stage, isInside: bounds.contains(convert(point, from: nil))) {
                onDeepPress()
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
#endif
