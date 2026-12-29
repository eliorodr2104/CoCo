#if os(macOS)
import CoreGraphics
import Metal

/// What every flight of a quote's words is drawn with. Made once, off the main thread, as the composer appears.
nonisolated final class QuoteLiftRenderer: Sendable {

    /// `QuoteLiftWord` in the shader.
    struct Word {

        var page : SIMD4<Float>
        var card : SIMD4<Float>
        /// When it leaves, as a part of the whole flight.
        var start: Float
        var flies: Float
    }

    /// `QuoteLiftUniforms` in the shader.
    struct Uniforms {

        /// Origins and sizes, all in one space: of what is drawn on, and of the two pictures.
        var canvas   : SIMD4<Float>
        var page     : SIMD4<Float>
        var card     : SIMD4<Float>
        var progress : Float
        /// How much of the whole flight each word takes.
        var window   : Float
    }

    /// Nil without Metal: the card then opens without them.
    static let shared = QuoteLiftRenderer()

    let device  : any MTLDevice
    let queue   : any MTLCommandQueue
    let pipeline: any MTLRenderPipelineState

    private init?() {
        guard let device   = MTLCreateSystemDefaultDevice(),
              let queue    = device.makeCommandQueue(),
              let library  = device.makeDefaultLibrary(),
              let vertex   = library.makeFunction(name: "quoteLiftVertex"),
              let fragment = library.makeFunction(name: "quoteLiftFragment")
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
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }

        self.device   = device
        self.queue    = queue
        self.pipeline = pipeline
    }

    func texture(of image: CGImage) -> (any MTLTexture)? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width      : image.width,
            height     : image.height,
            mipmapped  : false
        )
        descriptor.usage = .shaderRead
        guard let context = Self.context(width: image.width, height: image.height), let data = context.data,
              let texture = device.makeTexture(descriptor: descriptor)
        else { return nil }

        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        texture.replace(
            region     : MTLRegionMake2D(0, 0, image.width, image.height),
            mipmapLevel: 0,
            withBytes  : data,
            bytesPerRow: context.bytesPerRow
        )
        return texture
    }

    /// Clear, with the pixels a texture takes.
    static func context(width: Int, height: Int) -> CGContext? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        return CGContext(
            data            : nil,
            width           : width,
            height          : height,
            bitsPerComponent: 8,
            bytesPerRow     : width * 4,
            space           : space,
            bitmapInfo      : CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        )
    }
}
#endif
