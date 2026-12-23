#if os(macOS)
import CoreGraphics
import Metal

/// What every piece in flight is drawn with. Made once, the first time one flies.
nonisolated final class PieceRenderer: Sendable {

    /// `PieceUniforms` in the shader.
    struct Uniforms {

        /// Origins and sizes, all in one space: of what is drawn on, of the piece, and of the place it goes to.
        var canvas   : SIMD4<Float>
        var card     : SIMD4<Float>
        var slot     : SIMD4<Float>
        var light    : SIMD4<Float>
        var velocity : SIMD2<Float>
        var press    : SIMD2<Float>
        var progress : Float
        var lift     : Float
        var radius   : Float
        var closeness: Float
        var pressure : Float
        var blur     : Float
        var wave     : Float
    }

    /// Two triangles for each cell of the sheet in the shader.
    static let vertexCount = 24 * 16 * 6

    /// Nil without Metal: a piece is then in the composer without having flown there.
    static let shared = PieceRenderer()

    let base    : QuoteLiftRenderer
    let pipeline: any MTLRenderPipelineState

    private init?() {
        // The same device, queue and way to make a texture as a quote's words.
        guard let base     = QuoteLiftRenderer.shared,
              let library  = base.device.makeDefaultLibrary(),
              let vertex   = library.makeFunction(name: "pieceVertex"),
              let fragment = library.makeFunction(name: "pieceFragment")
        else { return nil }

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
        guard let pipeline = try? base.device.makeRenderPipelineState(descriptor: descriptor) else { return nil }

        self.base     = base
        self.pipeline = pipeline
    }

    /// `image` with its smaller copies, which are what it is out of focus.
    func texture(of image: CGImage) -> (any MTLTexture)? {
        guard let sharp = base.texture(of: image) else { return nil }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width      : image.width,
            height     : image.height,
            mipmapped  : true
        )
        descriptor.usage       = .shaderRead
        descriptor.storageMode = .private
        guard let copies = base.device.makeTexture(descriptor: descriptor), let commands = base.queue.makeCommandBuffer(),
              let encoder = commands.makeBlitCommandEncoder() else { return sharp }

        encoder.copy(from: sharp, sourceSlice: 0, sourceLevel: 0, to: copies, destinationSlice: 0, destinationLevel: 0, sliceCount: 1, levelCount: 1)
        if copies.mipmapLevelCount > 1 { encoder.generateMipmaps(for: copies) }
        encoder.endEncoding()
        commands.commit()
        return copies
    }
}
#endif
