#if os(macOS)
import AppKit

/// Lies over the window from the last onboarding screen to the workspace, and shows what
/// `OnboardingDepartureRenderer` makes of the two. It takes no clicks: whoever clicks or types is done
/// watching, and the event goes to the workspace.
final class OnboardingDepartureWindow: AppearanceTransitionWindow {

    /// Called once, as soon as the workspace is no longer waited for.
    var onEnd: (() -> Void)?

    /// Somebody clicked or typed.
    private(set) var isCutShort = false

    let light = CAMetalLayer()

    private var monitor : Any?
    private var isPlaying = false

    override init(
        covering window: NSWindow,
        picture image  : CGImage
    ) {
        super.init(covering: window, picture: image)

        let scale = window.backingScaleFactor
        light.device          = OnboardingDepartureRenderer.device
        light.pixelFormat     = .bgra8Unorm
        light.colorspace      = OnboardingDeparturePicture.colorSpace(of: image)
        light.framebufferOnly = true
        // Or the system would compose the whole workspace under it again with every frame.
        light.isOpaque        = true
        light.cornerCurve     = .continuous
        light.masksToBounds   = true
        light.contentsScale   = scale
        light.frame           = CGRect(origin: .zero, size: window.frame.size)
        light.drawableSize    = CGSize(width: image.width, height: image.height)
        // Over the picture, which is there until the first frame is.
        picture.addSublayer(light)

        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown]
        ) { [weak self] event in
            // The Return that finished onboarding may still be held down.
            if event.type != .keyDown || !event.isARepeat {
                self?.cutShort()
            }
            return event
        }
        // Whatever the picture no longer fits is better gone than stretched.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(coveredWindowDidResize),
            name    : NSWindow.didResizeNotification,
            object  : window
        )
    }

    /// Rounds the light like the window under it.
    func round(to corner: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        light.cornerRadius = corner
        CATransaction.commit()
    }

    /// From here on a click or a key ends it at once. Before, the workspace is not there yet.
    func play() {
        isPlaying = true
        // Drawn all over by now, so it would only show through the window's round corners.
        picture.contents = nil
    }

    /// A short fade of whatever is still covered.
    func leave() {
        end()
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.remove()
        }
        fadeOut()
        CATransaction.commit()
    }

    override func remove() {
        end()
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        light.removeFromSuperlayer()
        super.remove()
        // AppKit may keep a closed window around for longer than its drawables are worth.
        contentView = nil
    }

    private func cutShort() {
        guard !isCutShort else { return }

        isCutShort = true
        if isPlaying {
            leave()
        }
    }

    private func end() {
        let ended = onEnd
        onEnd = nil
        ended?()
    }

    @objc
    private func coveredWindowDidResize() {
        isCutShort = true
        if isPlaying {
            remove()
        }
    }
}
#endif
