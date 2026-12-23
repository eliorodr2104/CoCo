#if os(macOS)
import AppKit
import SwiftUI

/// Escape, or a click anywhere else in the window, whatever has the keyboard. Put it behind the view that
/// has to close.
struct OutsideDismissal: NSViewRepresentable {

    let isActive : Bool
    let onDismiss: () -> Void

    func makeNSView(context: Context) -> Watcher {
        Watcher()
    }

    func updateNSView(
        _ view : Watcher,
        context: Context
    ) {
        view.onDismiss = onDismiss
        view.isActive  = isActive
    }

    static func dismantleNSView(
        _ view     : Watcher,
        coordinator: ()
    ) {
        view.isActive = false
    }

    final class Watcher: NSView {

        var onDismiss: (() -> Void)?

        var isActive = false {
            didSet {
                guard isActive != oldValue else { return }

                isActive ? start() : stop()
            }
        }

        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        private func start() {
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .keyDown]
            ) { [weak self] event in
                guard let self, event.window === window else { return event }

                if event.type == .keyDown {
                    guard event.keyCode == 53 else { return event }

                    onDismiss?()
                    return nil
                }
                if !bounds.contains(convert(event.locationInWindow, from: nil)) {
                    onDismiss?()
                }
                return event
            }
        }

        private func stop() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
            monitor = nil
        }
    }
}
#endif
