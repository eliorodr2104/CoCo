#if os(macOS)
import AppKit
import QuartzCore

/// What moves on a comment's card while an agent is at it. Core Animation plays it, as in `ProviderShimmerView`: the main
/// thread does nothing for it.
@MainActor
class CommentMotionView: NSView {

    private static let key = "coco.comment.motion"

    /// The one layer that moves, and how it does.
    private let mover : CALayer
    private let motion: CAAnimation

    /// Whether it is to, wherever that can be seen.
    var moves = false {
        didSet { update() }
    }

    init(_ mover: CALayer, by motion: CAAnimation) {
        self.mover  = mover
        self.motion = motion
        super.init(frame: .zero)
        wantsLayer = true
        motion.repeatCount             = .infinity
        motion.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    var isMoving: Bool { mover.animation(forKey: Self.key) != nil }

    /// A layer drops its animations when it leaves the window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        update()
    }

    override func viewDidHide() {
        super.viewDidHide()
        update()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        update()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    private func update() {
        guard moves, window != nil, !isHiddenOrHasHiddenAncestor else {
            mover.removeAnimation(forKey: Self.key)
            return
        }
        guard !isMoving else { return }

        mover.add(motion, forKey: Self.key)
    }
}
#endif
