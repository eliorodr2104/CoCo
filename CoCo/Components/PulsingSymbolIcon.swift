#if os(macOS)
import AppKit
import QuartzCore
import SwiftUI

/// PulsingSymbolIcon renders an SF Symbol inside a layer-backed `NSView` and drives its pulse
/// purely through CoreAnimation (`CAAnimationGroup`) on the render server.
///
/// Using CoreAnimation keeps the pulsing indicator off the main thread during idle work,
/// avoiding continuous SwiftUI body invalidations caused by repeating `.symbolEffect` modifiers.
struct PulsingSymbolIcon: NSViewRepresentable {

    let systemName : String
    let pointSize  : CGFloat
    let weight     : NSFont.Weight
    let tintColor  : Color
    let isAnimating: Bool

    init(
        systemName : String,
        pointSize  : CGFloat = 13,
        weight     : NSFont.Weight = .medium,
        tintColor  : Color = .accentColor,
        isAnimating: Bool = true
    ) {
        self.systemName  = systemName
        self.pointSize   = pointSize
        self.weight      = weight
        self.tintColor   = tintColor
        self.isAnimating = isAnimating
    }

    func makeNSView(context: Context) -> SymbolView {
        let view = SymbolView()
        apply(to: view)
        return view
    }

    func updateNSView(
        _ nsView: SymbolView,
        context : Context
    ) {
        apply(to: nsView)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView    : SymbolView,
        context   : Context
    ) -> CGSize? {
        nsView.intrinsicContentSize
    }

    private func apply(to view: SymbolView) {
        view.configure(
            systemName : systemName,
            pointSize  : pointSize,
            weight     : weight,
            tintColor  : NSColor(tintColor),
            isAnimating: isAnimating && !MotionPreferences.reducesMotion
        )
    }

    /// SymbolView hosts a single centered `CALayer` displaying a tinted SF Symbol and
    /// attaches a repeating opacity/scale `CAAnimationGroup` while visible and active.
    final class SymbolView: NSView {

        private static let animationKey: String = "coco.pulsingSymbol.pulse"

        private let iconLayer: CALayer = CALayer()

        private var systemName : String = ""
        private var pointSize  : CGFloat = 13
        private var weight     : NSFont.Weight = .medium
        private var tintColor  : NSColor = .controlAccentColor
        private var isAnimating: Bool = false

        private var renderedKey: RenderKey?

        private struct RenderKey: Equatable {

            let systemName: String
            let pointSize : CGFloat
            let weightRaw : CGFloat
            let scale     : CGFloat
            let color     : NSColor
            let appearance: NSAppearance.Name?
        }

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer           = true
            layer?.masksToBounds = false

            iconLayer.anchorPoint     = CGPoint(
                x: 0.5,
                y: 0.5
            )
            iconLayer.contentsGravity = .resizeAspect
            layer?.addSublayer(iconLayer)

            setAccessibilityRole(.image)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        func configure(
            systemName : String,
            pointSize  : CGFloat,
            weight     : NSFont.Weight,
            tintColor  : NSColor,
            isAnimating: Bool
        ) {
            self.systemName  = systemName
            self.pointSize   = pointSize
            self.weight      = weight
            self.tintColor   = tintColor
            self.isAnimating = isAnimating

            updateSymbolImageIfNeeded()
            updateAnimation()
        }

        override var intrinsicContentSize: NSSize {
            let side = max(
                ceil(pointSize + 4),
                ceil(max(iconLayer.bounds.width, iconLayer.bounds.height))
            )
            return NSSize(
                width : side,
                height: side
            )
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            iconLayer.position = CGPoint(
                x: bounds.midX,
                y: bounds.midY
            )
            CATransaction.commit()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateSymbolImageIfNeeded()
            updateAnimation()
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            updateSymbolImageIfNeeded()
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            updateSymbolImageIfNeeded()
        }

        private func updateSymbolImageIfNeeded() {
            guard !systemName.isEmpty else { return }

            let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
            let appearanceName = effectiveAppearance.bestMatch(
                from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]
            )

            var resolvedColor = tintColor
            effectiveAppearance.performAsCurrentDrawingAppearance {
                resolvedColor = tintColor.usingColorSpace(.sRGB) ?? tintColor
            }

            let key = RenderKey(
                systemName: systemName,
                pointSize : pointSize,
                weightRaw : weight.rawValue,
                scale     : scale,
                color     : resolvedColor,
                appearance: appearanceName
            )
            guard key != renderedKey else { return }

            renderedKey = key

            guard let baseImage = NSImage(
                systemSymbolName        : systemName,
                accessibilityDescription: nil
            ) else {
                iconLayer.contents = nil
                return
            }

            let sizeConfig = NSImage.SymbolConfiguration(
                pointSize: pointSize,
                weight   : weight
            )
            let colorConfig = NSImage.SymbolConfiguration(paletteColors: [resolvedColor])
            let configured  = baseImage.withSymbolConfiguration(sizeConfig.applying(colorConfig))
                ?? baseImage.withSymbolConfiguration(sizeConfig)
                ?? baseImage

            let imageSize = configured.size
            var rect      = NSRect(
                origin: .zero,
                size  : imageSize
            )

            var cgImage: CGImage?
            effectiveAppearance.performAsCurrentDrawingAppearance {
                cgImage = configured.cgImage(
                    forProposedRect: &rect,
                    context        : nil,
                    hints          : nil
                )
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            iconLayer.contents      = cgImage
            iconLayer.contentsScale = scale
            iconLayer.bounds        = CGRect(
                origin: .zero,
                size  : imageSize
            )
            iconLayer.position      = CGPoint(
                x: bounds.midX,
                y: bounds.midY
            )
            CATransaction.commit()
            invalidateIntrinsicContentSize()
        }

        private func updateAnimation() {
            let shouldAnimate = isAnimating && window != nil
            guard shouldAnimate else {
                iconLayer.removeAnimation(forKey: Self.animationKey)
                return
            }
            guard iconLayer.animation(forKey: Self.animationKey) == nil else { return }

            let opacityAnimation       = CABasicAnimation(keyPath: "opacity")
            opacityAnimation.fromValue = 1.0
            opacityAnimation.toValue   = 0.35

            let scaleAnimation       = CABasicAnimation(keyPath: "transform.scale")
            scaleAnimation.fromValue = 1.0
            scaleAnimation.toValue   = 0.92

            let group                   = CAAnimationGroup()
            group.animations            = [opacityAnimation, scaleAnimation]
            group.duration              = 0.9
            group.autoreverses          = true
            group.repeatCount           = .infinity
            group.timingFunction        = CAMediaTimingFunction(name: .easeInEaseOut)
            group.isRemovedOnCompletion = false

            iconLayer.add(
                group,
                forKey: Self.animationKey
            )
        }
    }
}
#endif
