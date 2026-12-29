#if os(macOS)
import AppKit
import Metal
import QuartzCore

/// Light that runs once along the outline of a rounded rectangle, both ways from its leading side, and goes out:
/// something was decided, or something went wrong that can be put right.
///
/// The view is `room` larger than the outline on every side, for the bloom. It has a clock and pixels only
/// while the light runs, and shows nothing under Reduce Motion.
@MainActor
final class NeonEdgeView: NSView {

    /// `NeonUniforms` in the shader.
    private struct Uniforms {
        var head    : SIMD4<Float>
        var tail    : SIMD4<Float>
        var size    : SIMD2<Float>
        var room    : Float
        var radius  : Float
        var progress: Float
    }

    static let room: CGFloat = 22
    static let duration: CFTimeInterval = 1.5

    private static let device   = MTLCreateSystemDefaultDevice()
    private static let queue    = device?.makeCommandQueue()
    private static let pipeline = makePipeline()

    private let metalLayer = CAMetalLayer()
    private var link  : CADisplayLink?
    private var start : CFTimeInterval = 0
    private var radius: CGFloat = 0
    private var colors: (head: SIMD4<Float>, tail: SIMD4<Float>) = (.zero, .zero)

    override init(frame: NSRect) {
        super.init(frame: frame)

        wantsLayer = true
        layer?.masksToBounds       = false
        metalLayer.device          = Self.device
        metalLayer.pixelFormat     = .bgra8Unorm
        metalLayer.colorspace      = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.isOpaque        = false
        metalLayer.isHidden        = true
        // Shown in the same pass that draws it and that sizes it, so nothing of the last light flashes or stretches.
        metalLayer.presentsWithTransaction = true
        layer?.addSublayer(metalLayer)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    isolated deinit {
        link?.invalidate()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Runs the light, `head` its colour where it is and `tail` where it was.
    func play(
        head  : NSColor,
        tail  : NSColor,
        radius: CGFloat
    ) {
        stop()
        guard !MotionPreferences.reducesMotion, window != nil, Self.pipeline != nil else { return }

        self.radius = radius
        effectiveAppearance.performAsCurrentDrawingAppearance {
            colors = (Self.vector(head), Self.vector(tail))
        }
        start    = CACurrentMediaTime()
        let link = displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.isHidden     = true
        metalLayer.drawableSize = CGSize(width: 1, height: 1)
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() }
    }

    override func viewDidHide() {
        super.viewDidHide()
        stop()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let progress = (CACurrentMediaTime() - start) / Self.duration
        progress < 1 ? draw(Float(progress)) : stop()
    }

    private func draw(_ progress: Float) {
        guard let pipeline = Self.pipeline, let window, bounds.width > 0, bounds.height > 0 else { return }

        let scale = window.backingScaleFactor
        let size  = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        metalLayer.frame         = bounds
        metalLayer.contentsScale = scale
        if metalLayer.drawableSize != size { metalLayer.drawableSize = size }
        guard let drawable = metalLayer.nextDrawable(), let commands = Self.queue?.makeCommandBuffer() else { return }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture     = drawable.texture
        pass.colorAttachments[0].loadAction  = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor  = MTLClearColorMake(0, 0, 0, 0)
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }

        var uniforms = Uniforms(
            head    : colors.head,
            tail    : colors.tail,
            size    : SIMD2(Float(bounds.width), Float(bounds.height)),
            room    : Float(Self.room),
            radius  : Float(radius),
            progress: progress
        )
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilScheduled()
        drawable.present()
        metalLayer.isHidden = false
    }

    private static func vector(_ color: NSColor) -> SIMD4<Float> {
        guard let color = color.usingColorSpace(.sRGB) else { return SIMD4(1, 1, 1, 1) }

        return SIMD4(Float(color.redComponent), Float(color.greenComponent), Float(color.blueComponent), 1)
    }

    private static func makePipeline() -> (any MTLRenderPipelineState)? {
        guard let library  = device?.makeDefaultLibrary(),
              let vertex   = library.makeFunction(name: "neonEdgeVertex"),
              let fragment = library.makeFunction(name: "neonEdgeFragment") else { return nil }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction   = vertex
        descriptor.fragmentFunction = fragment
        let color = descriptor.colorAttachments[0]
        color?.pixelFormat                 = .bgra8Unorm
        color?.isBlendingEnabled           = true
        color?.sourceRGBBlendFactor        = .one
        color?.sourceAlphaBlendFactor      = .one
        color?.destinationRGBBlendFactor   = .oneMinusSourceAlpha
        color?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        return try? device?.makeRenderPipelineState(descriptor: descriptor)
    }
}
#endif
