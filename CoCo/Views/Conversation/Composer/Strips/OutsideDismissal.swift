#if os(macOS)
import AppKit
import SwiftUI

/// Escape, or a click anywhere else in the window, whatever has the keyboard. Put it behind the view that
/// has to close. An input method in the middle of a word keeps its keys.
struct OutsideDismissal: NSViewRepresentable {

    let isActive : Bool
    let onDismiss: () -> Void
    /// What a click elsewhere does instead, when it is not the same as Escape.
    var onOutside: (() -> Void)?
    /// Command-Return.
    var onConfirm: (() -> Void)?
    /// The left arrow (-1) or the right one (1), unless they move among words being written.
    var onArrow  : ((Int) -> Void)?
    /// Up (-1) and down (1) too, as long as nothing in the window has the keyboard.
    var takesUpAndDown = false

    func makeNSView(context: Context) -> Watcher {
        Watcher()
    }

    func updateNSView(
        _ view : Watcher,
        context: Context
    ) {
        view.onDismiss = onDismiss
        view.onOutside = onOutside ?? onDismiss
        view.onConfirm = onConfirm
        view.onArrow   = onArrow
        view.takesUpAndDown = takesUpAndDown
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
        var onOutside: (() -> Void)?
        var onConfirm: (() -> Void)?
        var onArrow  : ((Int) -> Void)?
        var takesUpAndDown = false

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
                    return take(event) ? nil : event
                }
                if !bounds.contains(convert(event.locationInWindow, from: nil)) {
                    onOutside?()
                }
                return event
            }
        }

        private func take(_ key: NSEvent) -> Bool {
            if let field = window?.firstResponder as? NSTextView, field.hasMarkedText() {
                return false
            }
            // A note being written ends by itself, and moves in its own words.
            if window?.firstResponder is DiffNoteText { return false }
            switch key.keyCode {
                case 53:
                    onDismiss?()
                    return true
                // Return, and Enter on the keypad.
                case 36, 76:
                    guard let onConfirm, key.modifierFlags.contains(.command) else { return false }

                    onConfirm()
                    return true
                case 123, 124:
                    let isWriting = (window?.firstResponder as? NSTextView).map { $0.isEditable && !$0.string.isEmpty } ?? false
                    guard let onArrow, !isWriting, key.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) else { return false }

                    onArrow(key.keyCode == 123 ? -1 : 1)
                    return true
                case 125, 126:
                    guard takesUpAndDown, let onArrow, window?.firstResponder === window,
                          key.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift])
                    else { return false }

                    onArrow(key.keyCode == 126 ? -1 : 1)
                    return true
                default:
                    return false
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
