#if os(macOS)
import AppKit
import Testing
@testable import CoCo

/// The dots and the light of a card, which are to cost nothing where nobody sees them.
@MainActor
@Suite("Comment motion")
struct CommentMotionViewTests {

    private static func all() -> [CommentMotionView] { [CommentDots.Row(), CommentHalo.Light(radius: CoCoRadii.card)] }

    @Test("They move only while they are to, in a window, and not hidden with what they are in")
    func lifecycle() {
        for view in Self.all() {
            view.moves = true
            #expect(!view.isMoving)

            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            let card = NSView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
            window.contentView?.addSubview(card)
            card.addSubview(view)
            #expect(view.isMoving)

            view.moves = false
            #expect(!view.isMoving)
            view.moves = true
            #expect(view.isMoving)

            card.isHidden = true
            #expect(!view.isMoving)
            card.isHidden = false
            #expect(view.isMoving)

            card.removeFromSuperview()
            #expect(!view.isMoving)
        }
    }

    @Test("They are neither clicked nor read out")
    func isInert() {
        for view in Self.all() {
            view.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
            #expect(view.hitTest(CGPoint(x: 5, y: 5)) == nil)
            #expect(!view.isAccessibilityElement())
        }
    }
}
#endif
