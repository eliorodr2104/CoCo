#if os(macOS)
import CoreImage

/// A window's picture out of focus, twice over. Made once, off the main thread: what moves afterwards is only how much
/// of each is seen.
nonisolated struct UpdateCurtainPicture: Sendable {

    let soft: CGImage
    let deep: CGImage

    /// In points.
    private static let blurs: (soft: CGFloat, deep: CGFloat) = (7, 26)
    /// They are drawn at a quarter of the size, which neither shows.
    private static let reduction: CGFloat = 0.25

    @concurrent
    static func make(of image: CGImage, scale: CGFloat) async -> UpdateCurtainPicture? {
        let small   = CIImage(cgImage: image).transformed(by: CGAffineTransform(scaleX: reduction, y: reduction))
        let context = CIContext(options: [.cacheIntermediates: false])
        guard let soft = draw(small, blur: blurs.soft * scale * reduction, space: image.colorSpace, in: context),
              let deep = draw(small, blur: blurs.deep * scale * reduction, space: image.colorSpace, in: context)
        else { return nil }

        return UpdateCurtainPicture(soft: soft, deep: deep)
    }

    /// The colours run past the window's round corners, and its shape is cut out of them again.
    private static func draw(
        _ picture : CIImage,
        blur      : CGFloat,
        space     : CGColorSpace?,
        in context: CIContext
    ) -> CGImage? {
        let frame   = picture.extent.integral
        let colours = picture
            .clampedToExtent()
            .applyingGaussianBlur(sigma: blur)
            .cropped(to: frame)
            .unpremultiplyingAlpha()
            .settingAlphaOne(in: frame)
        let shaped  = colours.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: picture])
        return context.createCGImage(shaped, from: frame, format: .RGBA8, colorSpace: space ?? CGColorSpaceCreateDeviceRGB())
    }
}
#endif
