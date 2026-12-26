#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// A view of AppKit's over the columns takes the pointer that resizes them, even one that lets clicks through.
@MainActor
@Suite("What lies over the shell")
struct ShellOverlayTests {

    private static let size = CGSize(width: 900, height: 600)

    private func host(_ view: some View) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view.frame(width: Self.size.width, height: Self.size.height))
        window.contentView?.layoutSubtreeIfNeeded()
        return window
    }

    /// How far to the right the views in `window` go.
    private func reach(in window: NSWindow) -> CGFloat {
        func edges(_ view: NSView) -> [CGFloat] {
            view.subviews.flatMap { [$0.bounds.isEmpty ? 0 : $0.convert($0.bounds, to: nil).maxX] + edges($0) }
        }
        return window.contentView.map(edges)?.max() ?? 0
    }

    private func settle(_ window: NSWindow) async throws {
        try await Task.sleep(for: .milliseconds(50))
        window.contentView?.layoutSubtreeIfNeeded()
    }

    @Test("The sidebar's toolbar stays in the sidebar until its panel is open")
    func toolbar() async throws {
        let model = SidebarViewModel()
        model.toolbarSlot = CGRect(x: 10, y: 60, width: 252, height: 32)
        let window = host(SidebarToolbarLayer(model: model, onNewChat: {}))
        defer { window.close() }

        #expect(reach(in: window) > 0)
        #expect(reach(in: window) <= model.toolbarSlot.maxX)

        model.showsFilters = true
        try await settle(window)
        #expect(reach(in: window) > model.toolbarSlot.maxX + SidebarFilterPanel.width / 2)
    }

    @Test("A piece has the window to fly over, and nothing of it before and after")
    func piece() async throws {
        let flight = PieceFlight()
        let window = host(PieceFlightView(flight: flight))
        defer { window.close() }
        #expect(reach(in: window) == 0)

        let context = try #require(CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let load = PieceFlight.Load(
            quote : MessageQuote(messageID: UUID(), authorID: UUID(), text: "git push", kind: .command),
            image : try #require(context.makeImage()),
            source: CGRect(x: 100, y: 100, width: 80, height: 40),
            radius: 8
        )
        flight.press(load, at: CGPoint(x: 120, y: 120)) {}
        try await settle(window)
        #expect(reach(in: window) == Self.size.width)

        flight.grab(at: CGPoint(x: 120, y: 120))
        flight.drop()
        flight.settle()
        try await settle(window)
        #expect(flight.load == nil)
        #expect(reach(in: window) == 0)
    }
}
#endif
