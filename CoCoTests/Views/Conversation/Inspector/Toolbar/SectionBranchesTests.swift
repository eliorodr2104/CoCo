#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The lines from the tab of the changes down to the comparisons, looked at where they end.
@MainActor
struct SectionBranchesTests {

    private static let size = CGSize(width: 400, height: 30)

    private func lines(to tips: [CGFloat], chosen: Int) -> some View {
        SectionBranches(
            root  : CGPoint(x: 20, y: 0),
            tips  : tips,
            chosen: tips[chosen],
            choice: [.uncommitted, .staged][chosen],
            isOpen: true,
            height: Self.size.height
        )
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\._accessibilityReduceMotion, false)
    }

    /// How far along the light ends: it is the only thing there that is not paler than half.
    private func light(in host: NSView) throws -> CGFloat {
        host.layoutSubtreeIfNeeded()
        let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: picture)
        let scale = CGFloat(picture.pixelsWide) / host.bounds.width
        let row   = Int((Self.size.height - 2) * scale)
        let lit   = (0 ..< picture.pixelsWide).filter { (picture.colorAt(x: $0, y: row)?.alphaComponent ?? 0) > 0.75 }
        return try (CGFloat(#require(lit.first)) + CGFloat(#require(lit.last)) + 1) / 2 / scale
    }

    @Test("The light stays on its line as the words move with the column, and slides to another word")
    func keepsToItsLine() async throws {
        let host   = NSHostingView(rootView: lines(to: [100, 200], chosen: 0))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView          = host
        defer { window.close() }
        #expect(try abs(light(in: host) - 100) <= 1)

        for step in 1 ... 5 {
            let tip = 100 + CGFloat(step) * 30
            host.rootView = lines(to: [tip, tip + 100], chosen: 0)
            #expect(try abs(light(in: host) - tip) <= 1)
        }

        host.rootView = lines(to: [250, 350], chosen: 1)
        #expect(try light(in: host) < 300)
        try await Task.sleep(for: .milliseconds(500))
        #expect(try abs(light(in: host) - 350) <= 1)
    }
}
#endif
