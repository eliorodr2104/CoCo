#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The divider beside `Details`, in a window that is on no screen.
@MainActor
@Suite("Details split")
struct DetailsSplitTests {

    private let split  = DetailsSplitController()
    private let window = NSWindow(
        contentRect: CGRect(x: -6000, y: -6000, width: 1200, height: 600),
        styleMask  : [.borderless],
        backing    : .buffered,
        defer      : false
    )

    init() {
        window.isReleasedWhenClosed  = false
        window.contentViewController = split
        resize(to: 1200)
    }

    private var column: CGFloat { split.column.isCollapsed ? 0 : split.details.view.frame.width }

    private func resize(to width: CGFloat) {
        window.setFrame(CGRect(x: -6000, y: -6000, width: width, height: 600), display: false)
        window.layoutIfNeeded()
    }

    private func pull(to width: CGFloat) {
        split.splitView.setPosition(split.splitView.bounds.width - width, ofDividerAt: 0)
        window.layoutIfNeeded()
    }

    @Test("They start closed, open as wide as they are to be, and leave the middle the rest")
    func opening() {
        #expect(column == 0)
        #expect(split.main.view.frame.width == 1200)
        split.show(true, isAnimated: false)
        window.layoutIfNeeded()
        #expect(abs(column - ChatInspector.width) <= 1)
        #expect(abs(split.main.view.frame.width + column - 1200) <= 1)

        split.show(false, isAnimated: false)
        window.layoutIfNeeded()
        #expect(column == 0)
        #expect(split.main.view.frame.width == 1200)
    }

    @Test("They can be pulled no wider and no narrower than they fit, and the window's own changes are the middle's")
    func bounds() {
        split.show(true, isAnimated: false)
        window.layoutIfNeeded()
        for (asked, given) in [(500, 500), (900, DetailsSplitController.maximumWidth), (321, 321)] as [(CGFloat, CGFloat)] {
            pull(to: asked)
            #expect(abs(column - given) <= 1, "\(column) for \(asked)")
        }
        pull(to: 500)
        resize(to: 1000)
        #expect(abs(column - 500) <= 1)
        resize(to: 1200)
        #expect(abs(column - 500) <= 1)
    }

    @Test("A picture is held at each step of a drag, and none is once the divider is let go")
    func holding() async throws {
        split.show(true, isAnimated: false)
        window.orderFrontRegardless()
        window.layoutIfNeeded()
        let edge = split.main.view.frame.width
        func event(_ type: NSEvent.EventType, _ way: CGFloat) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: edge - way, y: 300), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        var held: [Bool] = []
        let steps = NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: split.main.view, queue: nil) { _ in
            MainActor.assumeIsolated { held.append(split.isPictureHeld) }
        }
        defer { NotificationCenter.default.removeObserver(steps) }
        // All there at once, with no rest of the run loop in between.
        for way in [40, 80, 120] as [CGFloat] { NSApplication.shared.postEvent(try event(.leftMouseDragged, way), atStart: false) }
        NSApplication.shared.postEvent(try event(.leftMouseUp, 120), atStart: false)
        split.splitView.mouseDown(with: try event(.leftMouseDown, 0))

        #expect(abs(column - ChatInspector.width - 120) <= 1)
        // The first of them comes before its picture is held, and finds the one before.
        #expect(held.count > 1 && held.dropFirst().contains(true), "\(held)")
        let limit = ContinuousClock.now + .seconds(2)
        while split.isPictureHeld, ContinuousClock.now < limit { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!split.isPictureHeld)
        window.close()
    }

    @Test("Only what AppKit does by itself is told")
    func collapse() {
        var told: [Bool] = []
        split.onCollapse = { told.append($0) }
        split.show(true, isAnimated: false)
        split.show(false, isAnimated: false)
        split.show(true, isAnimated: false)
        #expect(told.isEmpty)

        split.column.isCollapsed = true
        #expect(told == [true])
        // Asked for what is there already.
        split.show(false, isAnimated: false)
        #expect(told == [true])
        split.column.isCollapsed = false
        #expect(told == [true, false])
    }
}
#endif
