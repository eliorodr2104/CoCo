#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Provider lights")
struct ProviderLightsViewTests {

    @Test("There is a light for each, and the glow moves only in a window while motion is welcome")
    func flow() {
        let view = ProviderLightsView()
        view.show(3, color: NSColor.green.cgColor)
        view.updateFlow(reducesMotion: false)
        #expect(view.glows.count == 3)
        #expect(!view.isMoving)

        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 40), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView?.addSubview(view)
        view.updateFlow(reducesMotion: false)
        #expect(view.isMoving)

        view.updateFlow(reducesMotion: true)
        #expect(!view.isMoving)

        // Another one is connected: all start together again.
        view.updateFlow(reducesMotion: false)
        view.show(4, color: NSColor.green.cgColor)
        #expect(view.glows.count == 4)
        #expect(!view.isMoving)
        view.updateFlow(reducesMotion: false)
        #expect(view.glows.allSatisfy { $0.animationKeys()?.isEmpty == false })

        view.isHidden = true
        #expect(!view.isMoving)
    }

    @Test("No light takes no room")
    func size() {
        #expect(ProviderLightsView.size(of: 0).width == 0)
        #expect(ProviderLightsView.size(of: 2).width > ProviderLightsView.size(of: 1).width)
    }
}
#endif
