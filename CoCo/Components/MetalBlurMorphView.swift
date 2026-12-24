#if os(macOS)
import AppKit
import CoreGraphics
import Metal
import QuartzCore

/// Plays a one-shot left-to-right GPU blur-morph sweep over arbitrary rasterized text images,
/// reusing the existing `metalBlurTextVertex` and `metalBlurTextFragment` Metal shaders.
///
/// The `CADisplayLink` runs only for the duration of the sweep and stops immediately afterwards.
@MainActor
final class MetalBlurMorphView: NSView {

    private struct Uniforms {

        var progress     : Float
        var bandWidth    : Float
        var maxBlurPixels: Float
        var padding      : Float
        var texelSize    : SIMD2<Float>
        var oldScale     : SIMD2<Float>
        var newScale     : SIMD2<Float>
    }

    private final class TimingLayer: CALayer {

        @NSManaged var metalProgress: CGFloat

        override class func needsDisplay(forKey key: String) -> Bool {
            if key == "metalProgress" {
                return false
            }
            return super.needsDisplay(forKey: key)
        }
    }

    /// The longest side a texture can have. Asking Metal for more ends the app.
    nonisolated static let maxTextureSide = 16_384

    private static let animationKey = "coco.metalBlurMorph.sweep"

    private let metalLayer   = CAMetalLayer()
    private let timingLayer  = TimingLayer()
    // Made once: a tool line starts a sweep each time its words change.
    private static let sharedDevice   = MTLCreateSystemDefaultDevice()
    private static let sharedQueue    = sharedDevice?.makeCommandQueue()
    private static let sharedPipeline = makePipeline(device: sharedDevice)

    private let device        = MetalBlurMorphView.sharedDevice
    private let commandQueue  = MetalBlurMorphView.sharedQueue
    private let pipelineState = MetalBlurMorphView.sharedPipeline

    private var displayLink       : CADisplayLink?
    private var transitionStart   : CFTimeInterval = 0
    private var transitionDuration: CFTimeInterval = 0
    private var transitionEnd     : CFTimeInterval = 0
    private var currentScale      : CGFloat = 2
    private var oldTexture        : (any MTLTexture)?
    private var newTexture        : (any MTLTexture)?
    private var onComplete        : (() -> Void)?

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        wantsLayer = true
        layer?.masksToBounds = false
        setAccessibilityElement(false)

        if let device, pipelineState != nil {
            metalLayer.device          = device
            metalLayer.pixelFormat     = .bgra8Unorm
            metalLayer.isOpaque        = false
            metalLayer.framebufferOnly = true
            metalLayer.colorspace      = CGColorSpace(name: CGColorSpace.sRGB)
            layer?.addSublayer(metalLayer)
        }

        timingLayer.opacity       = 0
        timingLayer.metalProgress = 1
        layer?.addSublayer(timingLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    isolated deinit {
        stop()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    /// Plays the blur-morph transition from `oldImage` (transparent if nil) into `newImage`.
    func play(
        from oldImage: CGImage?,
        to newImage  : CGImage,
        duration     : CFTimeInterval = 0.62,
        completion   : @escaping () -> Void
    ) {
        stop()

        guard !MotionPreferences.reducesMotion,
              window != nil,
              let device,
              pipelineState != nil,
              let destination = Self.makeTexture(from: newImage, device: device) else {
            completion()
            return
        }

        currentScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        oldTexture   = oldImage.flatMap { Self.makeTexture(from: $0, device: device) }
            ?? makeBlankTexture(device: device)
        newTexture   = destination
        onComplete   = completion

        updateMetalLayerFrame()

        let clampedDuration             = max(duration, 0.16)
        let animation                   = CABasicAnimation(keyPath: "metalProgress")
        animation.fromValue             = 0.0
        animation.toValue               = 1.0
        animation.duration              = clampedDuration
        animation.timingFunction        = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
        animation.isRemovedOnCompletion = false
        animation.fillMode              = .forwards

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        timingLayer.metalProgress = 1
        timingLayer.add(animation, forKey: Self.animationKey)
        CATransaction.commit()

        transitionStart    = CACurrentMediaTime()
        transitionDuration = clampedDuration
        transitionEnd      = transitionStart + clampedDuration

        let link = displayLink(
            target  : self,
            selector: #selector(stepDisplayLink(_:))
        )
        link.add(
            to     : .main,
            forMode: .common
        )
        displayLink = link
        drawFrame(progress: 0)
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        timingLayer.removeAnimation(forKey: Self.animationKey)
        onComplete = nil
    }

    override func layout() {
        super.layout()
        updateMetalLayerFrame()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil, let finish = onComplete {
            stop()
            finish()
        }
    }

    private func updateMetalLayerFrame() {
        let nextSize = CGSize(
            width : max(1, (bounds.width * currentScale).rounded()),
            height: max(1, (bounds.height * currentScale).rounded())
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.frame         = bounds
        metalLayer.contentsScale = currentScale
        metalLayer.drawableSize  = nextSize
        CATransaction.commit()
    }

    private func currentProgress() -> Float {
        let now     = CACurrentMediaTime()
        let elapsed = transitionDuration > 0
            ? min(max((now - transitionStart) / transitionDuration, 0), 1)
            : 1
        if elapsed <= 0 { return 0 }
        if elapsed >= 1 { return 1 }
        if let presentation = timingLayer.presentation() {
            let value = Float(min(max(presentation.metalProgress, 0), 1))
            if !(elapsed < 0.5 && value >= 0.999) {
                return value
            }
        }
        let inverse = 1 - elapsed
        return Float(1 - inverse * inverse * inverse)
    }

    @objc
    private func stepDisplayLink(_ link: CADisplayLink) {
        updateMetalLayerFrame()
        drawFrame(progress: currentProgress())

        if CACurrentMediaTime() >= transitionEnd {
            let finish = onComplete
            stop()
            finish?()
        }
    }

    private func drawFrame(progress: Float) {
        guard let pipelineState,
              let commandQueue,
              let oldTexture,
              let newTexture,
              metalLayer.drawableSize.width > 1,
              metalLayer.drawableSize.height > 1,
              let drawable = metalLayer.nextDrawable(),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        let passDescriptor = MTLRenderPassDescriptor()
        passDescriptor.colorAttachments[0].texture     = drawable.texture
        passDescriptor.colorAttachments[0].loadAction  = .clear
        passDescriptor.colorAttachments[0].storeAction = .store
        passDescriptor.colorAttachments[0].clearColor  = MTLClearColorMake(0, 0, 0, 0)

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor) else {
            return
        }

        var uniforms = Uniforms(
            progress     : progress,
            bandWidth    : 0.42,
            maxBlurPixels: Float(6.5 * currentScale),
            padding      : 0,
            texelSize    : SIMD2(
                1 / max(Float(newTexture.width), 1),
                1 / max(Float(newTexture.height), 1)
            ),
            oldScale     : SIMD2(1, 1),
            newScale     : SIMD2(1, 1)
        )

        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentTexture(oldTexture, index: 0)
        encoder.setFragmentTexture(newTexture, index: 1)
        encoder.setFragmentBytes(
            &uniforms,
            length: MemoryLayout<Uniforms>.stride,
            index : 0
        )
        encoder.drawPrimitives(
            type       : .triangleStrip,
            vertexStart: 0,
            vertexCount: 4
        )
        encoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    private func makeBlankTexture(device: any MTLDevice) -> (any MTLTexture)? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width      : 1,
            height     : 1,
            mipmapped  : false
        )
        descriptor.usage = [.shaderRead]
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        var zero: UInt32 = 0
        texture.replace(
            region     : MTLRegionMake2D(0, 0, 1, 1),
            mipmapLevel: 0,
            withBytes  : &zero,
            bytesPerRow: 4
        )
        return texture
    }

    /// Nil for an image larger than a texture can be, as well as when Metal has none to give.
    static func makeTexture(
        from image: CGImage,
        device    : any MTLDevice
    ) -> (any MTLTexture)? {
        let width  = max(1, image.width)
        let height = max(1, image.height)
        guard max(width, height) <= maxTextureSide,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data            : nil,
                  width           : width,
                  height          : height,
                  bitsPerComponent: 8,
                  bytesPerRow     : width * 4,
                  space           : colorSpace,
                  bitmapInfo      : CGBitmapInfo.byteOrder32Little.rawValue
                      | CGImageAlphaInfo.premultipliedFirst.rawValue
              ) else {
            return nil
        }

        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return nil }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width      : width,
            height     : height,
            mipmapped  : false
        )
        descriptor.usage = [.shaderRead]

        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(
            region     : MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0,
            withBytes  : data,
            bytesPerRow: width * 4
        )
        return texture
    }

    private static func makePipeline(device: (any MTLDevice)?) -> (any MTLRenderPipelineState)? {
        guard let device,
              let library = device.makeDefaultLibrary(),
              let vertexFunction = library.makeFunction(name: "metalBlurTextVertex"),
              let fragmentFunction = library.makeFunction(name: "metalBlurTextFragment") else {
            return nil
        }

        let descriptor                                             = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction                                  = vertexFunction
        descriptor.fragmentFunction                                = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat                 = .bgra8Unorm
        descriptor.colorAttachments[0].isBlendingEnabled           = true
        descriptor.colorAttachments[0].rgbBlendOperation           = .add
        descriptor.colorAttachments[0].alphaBlendOperation         = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor        = .one
        descriptor.colorAttachments[0].destinationRGBBlendFactor   = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor      = .one
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }
}
#endif
