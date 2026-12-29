#if os(macOS)
import AppKit
import SwiftUI

/// Placed inside a vertical `ScrollView`, removes horizontal scrolling and rubber-banding
/// from the AppKit scroll view that backs it, so trackpad swipes can only move vertically.
struct HorizontalScrollLock: NSViewRepresentable {
    func makeNSView(context: Context) -> LockView {
        LockView()
    }

    func updateNSView(_ nsView: LockView, context: Context) {}

    final class LockView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()

            guard let scrollView = enclosingScrollView else { return }

            scrollView.hasHorizontalScroller        = false
            scrollView.horizontalScrollElasticity   = .none
            scrollView.usesPredominantAxisScrolling = true
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }
    }
}
#endif
