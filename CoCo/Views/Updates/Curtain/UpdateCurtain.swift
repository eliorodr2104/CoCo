#if os(macOS)
import AppKit

/// Takes the app's windows off the screen before it restarts into a new version, and brings the first one of that version
/// back: out of focus and away, then out of focus and here. With Reduce Motion both are a short fade.
@MainActor
final class UpdateCurtain {

    /// Behind the workspace, to know its window before it is on screen.
    private final class Anchor: NSView {

        var onAttach: ((NSWindow) -> Void)?

        override func viewWillMove(toWindow window: NSWindow?) {
            super.viewWillMove(toWindow: window)
            if let window { onAttach?(window) }
        }
    }

    private static let fade = 0.34
    private static let calm = 0.18
    /// The window is shown as it is if the chat is not ready by then.
    private static let patience = Duration.seconds(3)

    private let anchorView = Anchor()
    private var cover : UpdateCurtainWindow?
    /// What was put out of sight, to be found again if the app stays.
    private var hidden: [NSWindow] = []

    /// `isArriving` keeps the window out of sight from its first frame, until `open` shows it.
    func anchor(isArriving: Bool) -> NSView {
        anchorView.onAttach = isArriving ? { $0.alphaValue = 0 } : nil
        return anchorView
    }

    // MARK: Before the restart

    /// Returns once nothing of the app is on screen.
    func close() async {
        let others = NSApplication.shared.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }
        hidden = others
        guard let window = anchorView.window, window.isVisible, !MotionPreferences.reducesMotion,
              let picture = await AppearanceTransition.pictures(of: [window], children: false)[window.windowNumber],
              let blurred = await UpdateCurtainPicture.make(of: picture, scale: window.backingScaleFactor)
        else {
            await fade(others, to: 0, in: Self.calm)
            return
        }
        let cover = UpdateCurtainWindow(over: window, picture: picture)
        cover.take(blurred)
        self.cover = cover
        // It has to be on screen before it moves.
        CATransaction.flush()
        try? await Task.sleep(for: .milliseconds(24))

        let time = cover.blur()
        try? await Task.sleep(for: .seconds(time))
        // From here on the cover is all there is of the window, its shadow too.
        cover.hasShadow   = true
        window.alphaValue = 0
        await fade([cover] + others.filter { $0 !== window }, to: 0, in: Self.fade)
    }

    /// The app did not quit after all.
    func reopen() {
        cover?.remove()
        cover = nil
        for window in hidden { window.alphaValue = 1 }
        hidden = []
    }

    // MARK: After it

    /// Shows the window for the first time, once `isReady`. Until its picture is there, it is `ground` all over.
    func open(ground: NSColor, when isReady: () -> Bool) async {
        guard let window = anchorView.window else { return }
        // Whatever goes wrong here, the window is there at the end of it.
        defer {
            anchorView.onAttach = nil
            window.alphaValue   = 1
        }
        let deadline = ContinuousClock.now + Self.patience
        while !isReady() || !window.isVisible, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(16))
        }
        // What was just read is laid out, and drawn once.
        try? await Task.sleep(for: .milliseconds(180))
        guard !MotionPreferences.reducesMotion, window.isVisible, let blank = Self.blank(for: window, ground: ground) else {
            await fade([window], to: 1, in: Self.calm)
            return
        }

        // A window that cannot be seen cannot be pictured either, so a plain cover goes over it first.
        let cover = UpdateCurtainWindow(over: window, picture: blank)
        defer { cover.remove() }
        cover.alphaValue = 0
        CATransaction.flush()
        await fade([cover], to: 1, in: 0.2)
        window.alphaValue = 1
        window.displayIfNeeded()
        try? await Task.sleep(for: .milliseconds(48))
        guard let picture = await AppearanceTransition.pictures(of: [window], children: false)[window.windowNumber],
              let blurred = await UpdateCurtainPicture.make(of: picture, scale: window.backingScaleFactor)
        else {
            await fade([cover], to: 0, in: Self.calm)
            return
        }
        cover.take(blurred)
        cover.startBlurred()
        let come = CATransition()
        come.type     = .fade
        come.duration = 0.3
        cover.contentView?.layer?.add(come, forKey: "come")
        try? await Task.sleep(for: .seconds(come.duration + 0.06))

        cover.picture.contents = picture
        let time = cover.clear()
        try? await Task.sleep(for: .seconds(time))
    }

    /// The window's own shape, in the colour of its ground.
    private static func blank(for window: NSWindow, ground: NSColor) -> CGImage? {
        let scale = window.backingScaleFactor
        let size  = window.frame.size
        guard let context = CGContext(
            data            : nil,
            width           : Int(size.width * scale),
            height          : Int(size.height * scale),
            bitsPerComponent: 8,
            bytesPerRow     : 0,
            space           : CGColorSpaceCreateDeviceRGB(),
            bitmapInfo      : CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.scaleBy(x: scale, y: scale)
        context.addPath(CoCoRadii.path(CGRect(origin: .zero, size: size), radius: CoCoRadii.window))
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            context.setFillColor(ground.cgColor)
        }
        context.fillPath()
        return context.makeImage()
    }

    private func fade(_ windows: [NSWindow], to alpha: CGFloat, in time: Double) async {
        await NSAnimationContext.runAnimationGroup { context in
            context.duration       = time
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            for window in windows { window.animator().alphaValue = alpha }
        }
    }
}
#endif
