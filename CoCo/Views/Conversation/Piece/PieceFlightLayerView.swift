#if os(macOS)
import AppKit
import Metal
import QuartzCore

/// The Metal layer a piece flies on, over the chat and the composer both. It has pixels and a clock only while
/// there is a flight.
final class PieceFlightLayerView: NSView {

    private let flight: PieceFlight
    private let metalLayer = CAMetalLayer()
    private var picture: (id: PieceFlight.Load.ID, texture: any MTLTexture)?
    private var link   : CADisplayLink?
    private var last   : CFTimeInterval = 0

    /// The light the piece catches, in the theme's accent.
    var light: NSColor = .controlAccentColor

    init(flight: PieceFlight) {
        self.flight = flight
        super.init(frame: .zero)

        wantsLayer = true
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.colorspace  = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.isOpaque    = false
        metalLayer.isHidden    = true
        // Shown in the same pass that draws it, so the end of the last flight never flashes at the start of one.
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

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// It gets its room as a flight starts, after `follow`: drawn here, the piece is there in the frame that takes it
    /// off the page.
    override func layout() {
        super.layout()
        if link != nil, metalLayer.isHidden { draw() }
    }

    /// Starts with a flight and stops by itself at its end.
    func follow() {
        guard link == nil, flight.load != nil, window != nil else { return }

        let link = displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        last      = CACurrentMediaTime()
        draw()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        flight.step(now - last)
        last = now
        flight.load == nil ? rest() : draw()
    }

    private func rest() {
        link?.invalidate()
        link    = nil
        picture = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.isHidden     = true
        metalLayer.drawableSize = CGSize(width: 1, height: 1)
        CATransaction.commit()
    }

    private func draw() {
        guard let load = flight.load, let renderer = PieceRenderer.shared, let window, bounds.width > 0, bounds.height > 0 else { return }

        if picture?.id != load.id {
            picture = renderer.texture(of: load.image).map { (load.id, $0) }
        }
        guard let picture else { return }

        let scale = window.backingScaleFactor
        let size  = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        metalLayer.device        = renderer.base.device
        metalLayer.frame         = bounds
        metalLayer.contentsScale = scale
        if metalLayer.drawableSize != size { metalLayer.drawableSize = size }
        guard let drawable = metalLayer.nextDrawable(), let commands = renderer.base.queue.makeCommandBuffer() else { return }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture     = drawable.texture
        pass.colorAttachments[0].loadAction  = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor  = MTLClearColorMake(0, 0, 0, 0)
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }

        var uniforms = uniforms(in: window)
        encoder.setRenderPipelineState(renderer.pipeline)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<PieceRenderer.Uniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<PieceRenderer.Uniforms>.stride, index: 0)
        encoder.setFragmentTexture(picture.texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: PieceRenderer.vertexCount, instanceCount: 2)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilScheduled()
        drawable.present()
        metalLayer.isHidden = false
    }

    private func uniforms(in window: NSWindow) -> PieceRenderer.Uniforms {
        let motion = flight.motion
        let isCalm = MotionPreferences.reducesMotion
        let place  = convert(bounds, to: nil)
        // SwiftUI's global space grows down from the top of the window.
        let canvas = CGRect(x: place.minX, y: window.frame.height - place.maxY, width: place.width, height: place.height)
        flight.stage = canvas
        var red: CGFloat = 1, green: CGFloat = 1, blue: CGFloat = 1
        effectiveAppearance.performAsCurrentDrawingAppearance {
            light.usingColorSpace(.sRGB)?.getRed(&red, green: &green, blue: &blue, alpha: nil)
        }
        return PieceRenderer.Uniforms(
            canvas   : Self.vector(canvas),
            card     : Self.vector(motion.frame),
            slot     : Self.vector(flight.target),
            light    : SIMD4(Float(red), Float(green), Float(blue), 1),
            velocity : motion.phase == .held ? SIMD2(Float(motion.velocity.dx), Float(motion.velocity.dy)) : .zero,
            press    : SIMD2(Float(motion.press.x), Float(motion.press.y)),
            progress : motion.phase == .absorbed || motion.phase == .done ? Float(motion.progress) : 0,
            lift     : Float(motion.lift),
            radius   : Float((flight.load?.radius ?? 0) * motion.frame.width / max(motion.source.width, 1)),
            closeness: flight.isOverComposer || motion.phase == .absorbed ? 1 : 0,
            pressure : isCalm ? 0 : Float(motion.pressure),
            blur     : isCalm ? 0 : Float(motion.blur),
            wave     : isCalm ? 1 : Float(motion.wave)
        )
    }

    private static func vector(_ rect: CGRect) -> SIMD4<Float> {
        SIMD4(Float(rect.minX), Float(rect.minY), Float(rect.width), Float(rect.height))
    }
}
#endif
