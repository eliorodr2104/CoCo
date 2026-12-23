#if os(macOS)
import AppKit
import Metal
import QuartzCore

/// The Metal layer a quote's words fly on. It has pixels only while there is a flight.
final class QuoteLiftLayerView: NSView {

    /// What one flight is drawn from.
    private struct Scene {

        let id   : QuoteLift.ID
        let page : any MTLTexture
        let card : any MTLTexture
        let words: any MTLBuffer
        let count: Int
        /// The last group leaves this long after the first, as a part of the whole flight.
        let spread: Float
    }

    private let metalLayer = CAMetalLayer()
    private var scene: Scene?
    /// The frame to draw next.
    private var next: (lift: QuoteLift?, corner: CGPoint, progress: Double, card: CGPoint)?

    override init(frame: NSRect) {
        super.init(frame: frame)

        wantsLayer = true
        metalLayer.device                  = QuoteLiftRenderer.shared?.device
        metalLayer.pixelFormat             = .bgra8Unorm
        metalLayer.colorspace              = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.isOpaque                = false
        // With the glass and the rest of the card, in one commit.
        metalLayer.presentsWithTransaction = true
        metalLayer.isHidden                = true
        layer?.addSublayer(metalLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Once for each commit, however often the frame changed, and never before the view has its size.
    override func layout() {
        super.layout()
        if let next {
            self.next = nil
            draw(next.lift, from: next.corner, progress: next.progress, card: next.card)
        }
    }

    func show(
        _ lift     : QuoteLift?,
        from corner: CGPoint,
        progress   : Double,
        card       : CGPoint
    ) {
        guard lift != nil || scene != nil else { return }

        next        = (lift, corner, progress, card)
        needsLayout = true
    }

    private func draw(
        _ lift     : QuoteLift?,
        from corner: CGPoint,
        progress   : Double,
        card       : CGPoint
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        guard let lift, let renderer = QuoteLiftRenderer.shared else {
            if scene != nil {
                scene                   = nil
                metalLayer.isHidden     = true
                metalLayer.drawableSize = CGSize(width: 1, height: 1)
            }
            return
        }

        if scene?.id != lift.id {
            scene = Self.scene(of: lift, with: renderer)
        }
        let scale = lift.scale
        let size  = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard let scene, size.width > 0, size.height > 0 else { return }

        metalLayer.frame         = bounds
        metalLayer.contentsScale = scale
        if metalLayer.drawableSize != size {
            metalLayer.drawableSize = size
        }
        draw(
            scene,
            with    : renderer,
            uniforms: QuoteLiftRenderer.Uniforms(
                canvas  : Self.vector(CGRect(origin: corner, size: bounds.size)),
                page    : Self.vector(lift.pageFrame),
                card    : Self.vector(CGRect(origin: card, size: lift.cardSize)),
                progress: Float(progress),
                window  : 1 - scene.spread
            )
        )
    }

    private func draw(
        _ scene      : Scene,
        with renderer: QuoteLiftRenderer,
        uniforms     : QuoteLiftRenderer.Uniforms
    ) {
        guard let drawable = metalLayer.nextDrawable(), let commands = renderer.queue.makeCommandBuffer() else { return }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture     = drawable.texture
        pass.colorAttachments[0].loadAction  = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor  = MTLClearColorMake(0, 0, 0, 0)
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }

        var uniforms = uniforms
        encoder.setRenderPipelineState(renderer.pipeline)
        encoder.setVertexBuffer(scene.words, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<QuoteLiftRenderer.Uniforms>.stride, index: 1)
        encoder.setFragmentTexture(scene.page, index: 0)
        encoder.setFragmentTexture(scene.card, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: scene.count)
        encoder.endEncoding()

        commands.commit()
        commands.waitUntilScheduled()
        drawable.present()
        metalLayer.isHidden = false
    }

    private static func scene(of lift: QuoteLift, with renderer: QuoteLiftRenderer) -> Scene? {
        // A hair of the space beside a word, for letters that lean out of theirs.
        let room: CGFloat = 0.75
        let last   = Float(lift.words.map(\.group).max() ?? 0)
        let spread = min(0.03 * last, 0.16)
        let words = lift.words.map { word in
            let page  = word.page.isNull ? .zero : word.page
            let share = page.isEmpty ? 1 : word.card.width / page.width
            return QuoteLiftRenderer.Word(
                page : vector(page.insetBy(dx: page.isEmpty ? 0 : -room, dy: 0)),
                card : vector(word.card.insetBy(dx: -room * share, dy: 0)),
                start: spread * Float(word.group) / max(last, 1),
                flies: word.flies ? 1 : 0
            )
        }
        guard !words.isEmpty,
              let page   = renderer.texture(of: lift.pageGlyphs),
              let card   = renderer.texture(of: lift.cardGlyphs),
              let buffer = renderer.device.makeBuffer(
                  bytes : words,
                  length: MemoryLayout<QuoteLiftRenderer.Word>.stride * words.count
              )
        else { return nil }

        return Scene(id: lift.id, page: page, card: card, words: buffer, count: words.count, spread: spread)
    }

    private static func vector(_ rect: CGRect) -> SIMD4<Float> {
        SIMD4(Float(rect.minX), Float(rect.minY), Float(rect.width), Float(rect.height))
    }
}
#endif
