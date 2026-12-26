#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Provider shimmer")
struct ProviderShimmerViewTests {

    @Test("The light moves only in a window, while it is seen and motion is welcome")
    func sweep() {
        let view = ProviderShimmerView(frame: CGRect(x: 40, y: 0, width: 80, height: 10))
        view.updateSweep(reducesMotion: false)
        #expect(!view.isMoving)

        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView?.addSubview(view)
        view.updateSweep(reducesMotion: false)
        #expect(view.isMoving)

        view.updateSweep(reducesMotion: true)
        #expect(!view.isMoving)

        view.updateSweep(reducesMotion: false)
        view.isHidden = true
        #expect(!view.isMoving)
    }
}
#endif
