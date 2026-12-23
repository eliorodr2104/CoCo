#if os(macOS)
import AppKit
import SwiftUI

/// Takes files and images dropped anywhere on the composer. It reaches a little past the body to feel
/// them come, is invisible to the pointer and registers only for what can be attached, so dragged text
/// still goes to the field.
struct ComposerDropTarget: NSViewRepresentable {

    /// Tells where the drag is in this view's space, `nil` once it is gone, and is told whether letting
    /// go there attaches.
    let onMove: (CGPoint?) -> Bool
    let onDrop: ([AttachmentSource], CGPoint) -> Void

    func makeNSView(context: Context) -> Catcher {
        let view = Catcher()
        view.registerForDraggedTypes([.fileURL] + ComposerPasteboard.imageTypes)
        return view
    }

    func updateNSView(
        _ view : Catcher,
        context: Context
    ) {
        view.onMove = onMove
        view.onDrop = onDrop
    }

    final class Catcher: NSView {

        var onMove: ((CGPoint?) -> Bool)?
        var onDrop: (([AttachmentSource], CGPoint) -> Void)?

        /// SwiftUI's space, which grows downward.
        override var isFlipped: Bool {
            true
        }

        /// A file held still asks for nothing.
        override func wantsPeriodicDraggingUpdates() -> Bool {
            false
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
            move(sender)
        }

        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
            move(sender)
        }

        override func draggingExited(_ sender: (any NSDraggingInfo)?) {
            _ = onMove?(nil)
        }

        override func draggingEnded(_ sender: any NSDraggingInfo) {
            _ = onMove?(nil)
        }

        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            guard move(sender) == .copy else { return false }

            let sources = ComposerPasteboard.sources(in: sender.draggingPasteboard)
            guard !sources.isEmpty else { return false }

            onDrop?(sources, place(of: sender))
            return true
        }

        private func move(_ sender: any NSDraggingInfo) -> NSDragOperation {
            onMove?(place(of: sender)) == true ? .copy : []
        }

        private func place(of sender: any NSDraggingInfo) -> CGPoint {
            convert(sender.draggingLocation, from: nil)
        }
    }
}
#endif
