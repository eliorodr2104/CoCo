#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The Send Message menu in its pane, with a real click.
@MainActor
@Suite("Shortcuts settings")
struct ShortcutsSettingsViewTests {

    /// The boxes of the controls, top to bottom: New Chat, Send Message, Stop Turn and on.
    private func boxes(in view: NSView, of host: NSView) -> [CGRect] {
        // SwiftUI draws the buttons itself; their focus rings are the only views with their frames.
        let own = String(describing: type(of: view)) == "_FocusRingView" ? [view.convert(view.bounds, to: host)] : []
        return own + view.subviews.flatMap { boxes(in: $0, of: host) }
    }

    @Test("Send Message has the recorder's box, opens with both keys and saves the chosen one")
    func sendMessageMenu() async throws {
        let services = AppServices.makePreviewServices()
        let window   = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 640), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: ShortcutsSettingsView(services: services, isAskingToReset: .constant(false))
            .frame(width: 640, height: 640))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(500))

        let boxes = boxes(in: host, of: host)
        try #require(boxes.count > 2)
        let (newChat, send) = (boxes[0], boxes[1])
        #expect(send.size == newChat.size)
        #expect(send.minX == newChat.minX)

        var titles: [String] = []
        let observer = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
            guard let menu = note.object as? NSMenu else { return }

            MainActor.assumeIsolated {
                // The items are filled in once the menu is up.
                if let timer = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + 0.2, 0, 0, 0, { _ in
                    MainActor.assumeIsolated {
                        titles = menu.items.map(\.title).filter { !$0.isEmpty }
                        if let other = menu.items.firstIndex(where: { $0.title == "⌘↩" }) {
                            menu.performActionForItem(at: other)
                        }
                        menu.cancelTrackingWithoutAnimation()
                    }
                }) {
                    CFRunLoopAddTimer(CFRunLoopGetMain(), timer, .commonModes)
                }
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        let location = host.convert(CGPoint(x: send.midX, y: send.midY), to: nil)
        func click(_ type: NSEvent.EventType) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        NSApp.postEvent(try click(.leftMouseUp), atStart: false)
        window.sendEvent(try click(.leftMouseDown))
        try await Task.sleep(for: .milliseconds(600))

        #expect(titles == ["↩", "⌘↩"])
        #expect(services.resolved(.sendsWithCommandReturn, in: nil).value)
    }
}
#endif
