#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
struct WindowLeaveReaderTests {

    @Test("It tells when its own window is left, and not when another one is or once it is out of it")
    func leaves() {
        var count  = 0
        let window = NSWindow(contentRect: CGRect(x: -6000, y: -6000, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        let other  = NSWindow(contentRect: CGRect(x: -6000, y: -6000, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        for made in [window, other] { made.isReleasedWhenClosed = false }
        window.contentView = NSHostingView(rootView: WindowLeaveReader { count += 1 })
        window.contentView?.layoutSubtreeIfNeeded()

        func leave(_ window: NSWindow) { NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window) }
        leave(other)
        #expect(count == 0)
        leave(window)
        #expect(count == 1)
        window.contentView = nil
        leave(window)
        #expect(count == 1)
        window.close()
        other.close()
    }
}
#endif
