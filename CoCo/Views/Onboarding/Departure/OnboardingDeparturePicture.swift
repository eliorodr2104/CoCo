#if os(macOS)
import CoreGraphics
import Metal
import MetalPerformanceShaders

/// A window's picture on the GPU, sharp and out of focus three times over.
nonisolated struct OnboardingDeparturePicture: @unchecked Sendable {

    // Written once, before anyone else has them, and only read from then on.
    let sharp  : any MTLTexture
    let blurred: any MTLTexture
    /// Corner radius of the pictured window, in points.
    let corner : CGFloat

    /// In points, from hardly out of focus to nothing but colours.
    private static let blurs: [CGFloat] = [3, 9, 24]
    /// The blurs are drawn at a quarter of the size, which none of them shows.
    private static let reduction = 2

    @concurrent
    static func make(
        of image: CGImage,
        scale   : CGFloat,
        on queue: any MTLCommandQueue
    ) async -> OnboardingDeparturePicture? {
        let device = queue.device
        guard let sharp = upload(image, to: device),
              let small = sharp.makeTextureView(
                  pixelFormat: sharp.pixelFormat,
                  textureType: .type2D,
                  levels     : reduction..<(reduction + 1),
                  slices     : 0..<1
              )
        else { return nil }

        let layout = MTLTextureDescriptor()
        layout.textureType = .type2DArray
        layout.pixelFormat = sharp.pixelFormat
        layout.width       = small.width
        layout.height      = small.height
        layout.arrayLength = blurs.count
        layout.usage       = [.shaderRead, .shaderWrite]
        layout.storageMode = .private
        guard let blurred = device.makeTexture(descriptor: layout),
              let commands = queue.makeCommandBuffer(),
              let copy = commands.makeBlitCommandEncoder()
        else { return nil }

        let corner = corner(of: sharp, scale: scale)
        copy.generateMipmaps(for: sharp)
        copy.endEncoding()
        for (index, radius) in blurs.enumerated() {
            guard let slice = blurred.makeTextureView(
                pixelFormat: blurred.pixelFormat,
                textureType: .type2D,
                levels     : 0..<1,
                slices     : index..<(index + 1)
            ) else { return nil }
            let blur = MPSImageGaussianBlur(device: device, sigma: Float(radius * scale) / Float(1 << reduction))
            // As if the picture went on past its edges, which stay opaque.
            blur.edgeMode = .clamp
            blur.encode(commandBuffer: commands, sourceTexture: small, destinationTexture: slice)
        }
        commands.commit()
        await commands.completed()
        return commands.status == .completed
            ? OnboardingDeparturePicture(sharp: sharp, blurred: blurred, corner: corner)
            : nil
    }

    /// Read off the picture, because no two windows agree on it: it changes with the system, with a
    /// toolbar, and is nothing in full screen.
    private static func corner(
        of picture: any MTLTexture,
        scale     : CGFloat
    ) -> CGFloat {
        var edge = [UInt32](repeating: 0, count: picture.width / 2)
        picture.getBytes(
            &edge,
            bytesPerRow: edge.count * MemoryLayout<UInt32>.stride,
            from       : MTLRegionMake2D(0, 0, edge.count, 1),
            mipmapLevel: 0
        )
        guard let start = edge.firstIndex(where: { $0 >> 24 == 255 }) else { return CoCoRadii.window }
        // A continuous corner takes this many radii of the edge it ends on, somewhere in the last pixel.
        return ((CGFloat(start) + 0.5) / scale / 1.528665).rounded()
    }

    /// Byte for byte in the picture's own colour space, which the layer it is shown in shares: the last
    /// frame has to be the window it uncovers.
    private static func upload(_ image: CGImage, to device: any MTLDevice) -> (any MTLTexture)? {
        guard let context = CGContext(
            data            : nil,
            width           : image.width,
            height          : image.height,
            bitsPerComponent: 8,
            bytesPerRow     : 0,
            space           : colorSpace(of: image),
            bitmapInfo      : CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else { return nil }
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))

        let layout = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width      : image.width,
            height     : image.height,
            mipmapped  : true
        )
        layout.usage = [.shaderRead, .renderTarget, .pixelFormatView]
        guard let data = context.data, let texture = device.makeTexture(descriptor: layout) else { return nil }
        texture.replace(
            region     : MTLRegionMake2D(0, 0, image.width, image.height),
            mipmapLevel: 0,
            withBytes  : data,
            bytesPerRow: context.bytesPerRow
        )
        return texture
    }

    static func colorSpace(of image: CGImage) -> CGColorSpace {
        if let space = image.colorSpace, space.model == .rgb, space.supportsOutput { return space }
        return CGColorSpaceCreateDeviceRGB()
    }
}
#endif
