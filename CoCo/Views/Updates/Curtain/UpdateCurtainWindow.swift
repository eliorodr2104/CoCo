#if os(macOS)
import AppKit

/// Lies over the window as it goes out of focus and away before a restart, and as it comes back into it after one. Two
/// blurred pictures fade over each other, one after the other, which looks like one blur and costs the screen two layers.
final class UpdateCurtainWindow: AppearanceTransitionWindow {

    private let soft  = CALayer()
    private let deep  = CALayer()
    private let shade = CALayer()

    /// Over `window` with a picture of it, or with none yet, in a plain colour.
    init(over window: NSWindow, picture image: CGImage) {
        super.init(covering: window, picture: image)

        for layer in [soft, deep, shade] {
            layer.frame   = picture.bounds
            layer.opacity = 0
            layer.actions = ["contents": NSNull(), "opacity": NSNull()]
            picture.addSublayer(layer)
        }
        shade.backgroundColor = NSColor.black.withAlphaComponent(window.effectiveAppearance.isDark ? 0.30 : 0.10).cgColor
        shade.cornerCurve     = .continuous
        shade.cornerRadius    = CoCoRadii.window
    }

    func take(_ blurred: UpdateCurtainPicture) {
        soft.contents = blurred.soft
        deep.contents = blurred.deep
    }

    /// Out of focus, in as long as it takes.
    func blur() -> CFTimeInterval {
        soft.morph("opacity", to: 1, duration: 0.22, timing: .easeIn)
        deep.morph("opacity", to: 1, duration: 0.34, delay: 0.14, timing: .easeInEaseOut)
        shade.morph("opacity", to: 1, duration: 0.42, timing: .easeInEaseOut)
        return 0.48
    }

    /// As far out of focus as it gets, from the start.
    func startBlurred() {
        soft.opacity = 1
        deep.opacity = 1
    }

    /// Back into focus. Its last frame is the window as it is.
    func clear() -> CFTimeInterval {
        deep.morph("opacity", to: 0, duration: 0.5, timing: .easeInEaseOut)
        soft.morph("opacity", to: 0, duration: 0.42, delay: 0.32, timing: .easeOut)
        return 0.76
    }

    override func remove() {
        for layer in [soft, deep, shade] { layer.contents = nil }
        super.remove()
    }
}
#endif
