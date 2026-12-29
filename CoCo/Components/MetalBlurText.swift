#if os(macOS)
import AppKit
import CoreGraphics
import CoreText
import Metal
import QuartzCore
import SwiftUI

/// MetalBlurText renders a single-line label via a `CAMetalLayer`. When its text changes, every
/// character turns into the new one in its own place, one shortly after the other from left to right.
///
/// Both texts are cached as textures and cut into glyphs, which one instanced draw each moves, blurs
/// and fades on the GPU. A `CADisplayLink` runs only while a change lasts, so resting labels cost
/// zero frames. With Reduce Motion the new text replaces the old one at once.
struct MetalBlurText: NSViewRepresentable {

    let runs    : [MetalBlurTextRun]
    let duration: CFTimeInterval
    /// Takes all the width it is offered, so what is next to it stays where it is.
    let fillsWidth: Bool
    /// The most it can have, where that is known before it is laid out: a text that is longer comes already cut to it.
    let maxWidth  : CGFloat?

    init(
        _ text    : String,
        font      : NSFont = .systemFont(ofSize: 13, weight: .medium),
        textColor : Color = .primary,
        duration  : CFTimeInterval = 0.56,
        fillsWidth: Bool = false,
        maxWidth  : CGFloat? = nil
    ) {
        self.init(
            [MetalBlurTextRun(text: text, font: font, color: textColor)],
            duration  : duration,
            fillsWidth: fillsWidth,
            maxWidth  : maxWidth
        )
    }

    /// One line of several `runs`, or of none yet. When they do not fit, each long one is cut at its end.
    init(
        _ runs    : [MetalBlurTextRun],
        duration  : CFTimeInterval = 0.56,
        fillsWidth: Bool = false,
        maxWidth  : CGFloat? = nil
    ) {
        self.runs       = runs
        self.duration   = duration
        self.fillsWidth = fillsWidth
        self.maxWidth   = maxWidth
    }

    func makeNSView(context: Context) -> RenderView {
        let view = RenderView()
        apply(to: view)
        return view
    }

    func updateNSView(
        _ nsView: RenderView,
        context : Context
    ) {
        apply(to: nsView)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView    : RenderView,
        context   : Context
    ) -> CGSize? {
        var natural = nsView.intrinsicContentSize
        if let maxWidth { natural.width = min(natural.width, maxWidth) }
        guard let width = proposal.width, width.isFinite else { return natural }

        return CGSize(
            width : fillsWidth ? width : min(natural.width, width),
            height: natural.height
        )
    }

    private func apply(to view: RenderView) {
        view.fillsWidth = fillsWidth
        view.maxWidth   = maxWidth
        view.configure(
            runs    : runs,
            duration: duration
        )
    }

    /// Matches `MetalBlurGlyphCell` in the shader.
    private struct Cell {

        var uvMin   : SIMD2<Float>
        var uvMax   : SIMD2<Float>
        var center  : SIMD2<Float>
        var halfSize: SIMD2<Float>
        var start   : Float
        var isShared: Float
    }

    /// Matches `MetalBlurGlyphUniforms` in the shader.
    private struct Uniforms {

        var canvas   : SIMD2<Float>
        var texelSize: SIMD2<Float>
        var progress : Float
        var window   : Float
        var isNew    : Float
        var scale    : Float
    }

    /// What a label says, with its colors as they are in the current appearance.
    private struct Content: Equatable {

        var runs  : [MetalBlurTextRun] = []
        var colors: [NSColor] = []
    }

    /// A text as it is drawn at rest, and where its glyphs are.
    private struct Line {

        let content: Content
        /// Width it is truncated to, or `nil` while it fits.
        let limit  : CGFloat?
        let texture: any MTLTexture
        let glyphs : [MetalBlurTextGlyph]
    }

    /// A text on its way in or out.
    private struct Layer {

        let texture: any MTLTexture
        let cells  : any MTLBuffer
        let count  : Int
        let isNew  : Bool
    }

    final class RenderView: NSView {

        private static let horizontalBleed: CGFloat = 6
        private static let verticalBleed: CGFloat = 6
        /// Room around the label for glyphs that rise, sink and blur.
        private static let outset: CGFloat = 6
        /// Part of the whole change that a single glyph takes.
        private static let glyphWindow: Float = 0.5

        private let metalLayer   = CAMetalLayer()
        private let fallbackView = NSTextField(labelWithString: "")

        // One pipeline for every label: a list shows many, and each would build its own on the main thread.
        private static let device        = MTLCreateSystemDefaultDevice()
        private static let commandQueue  = device?.makeCommandQueue()
        private static let pipelineState = makePipeline(device: device)

        private let device        = RenderView.device
        private let commandQueue  = RenderView.commandQueue
        private let pipelineState = RenderView.pipelineState

        var fillsWidth = false
        var maxWidth: CGFloat? {
            didSet { if maxWidth != oldValue { needsLayout = true } }
        }
        /// The room does not depend on the text, so it is known while that changes.
        private var knowsRoom: Bool { fillsWidth || maxWidth != nil }

        private var displayLink        : CADisplayLink?
        private var transitionStart    : CFTimeInterval = 0
        private var transitionDuration : CFTimeInterval = 0
        private var lastDrawableSize   : CGSize = .zero
        private var content         = Content()
        private var currentAppearance: NSAppearance.Name?
        private var currentScale    : CGFloat = 2
        /// Size of the whole text, even while it is truncated.
        private var measuredSize    : CGSize = .zero
        /// A label only changes from something that was on screen.
        private var hasPresented    = false

        private var line  : Line?
        /// The text on its way out.
        private var oldLine: Line?
        /// What is drawn: the resting text alone, or the old one and the new one while it changes.
        private var layers: [Layer] = []

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)

            wantsLayer = true
            layer?.masksToBounds = false

            if let device, pipelineState != nil {
                metalLayer.device          = device
                metalLayer.pixelFormat     = .bgra8Unorm
                metalLayer.isOpaque        = false
                metalLayer.framebufferOnly = true
                metalLayer.colorspace      = CGColorSpace(name: CGColorSpace.sRGB)
                metalLayer.contentsGravity = .left
                layer?.addSublayer(metalLayer)
                fallbackView.isHidden = true
            } else {
                fallbackView.lineBreakMode = .byTruncatingTail
                fallbackView.isBordered    = false
                fallbackView.drawsBackground = false
                fallbackView.isEditable    = false
                fallbackView.isSelectable  = false
                addSubview(fallbackView)
            }

            setAccessibilityRole(.staticText)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        isolated deinit {
            stopDisplayLink()
        }

        override var intrinsicContentSize: NSSize {
            measuredSize
        }

        func configure(
            runs    : [MetalBlurTextRun],
            duration: CFTimeInterval
        ) {
            let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
            let appearanceName = effectiveAppearance.bestMatch(
                from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]
            )

            var next = Content(runs: runs)
            effectiveAppearance.performAsCurrentDrawingAppearance {
                next.colors = runs.map { run in
                    let color = NSColor(run.color)
                    return color.usingColorSpace(.sRGB) ?? color
                }
            }

            let isFirstRender = line == nil && content.runs.isEmpty
            guard isFirstRender || next != content || appearanceName != currentAppearance || scale != currentScale
            else { return }

            // Pixels of another scale would not line up with the new ones.
            let previousLine = scale == currentScale ? line : nil

            content           = next
            currentAppearance = appearanceName
            currentScale      = scale

            setAccessibilityLabel(runs.map(\.text).joined(separator: " "))

            if pipelineState == nil {
                fallbackView.attributedStringValue = attributed(content, limit: nil)
                fallbackView.sizeToFit()
                let nextSize = CGSize(
                    width : ceil(fallbackView.frame.width),
                    height: ceil(fallbackView.frame.height)
                )
                if nextSize != measuredSize {
                    measuredSize = nextSize
                    invalidateIntrinsicContentSize()
                }
                fallbackView.frame = CGRect(
                    x     : 0,
                    y     : (bounds.height - nextSize.height) / 2,
                    width : nextSize.width,
                    height: nextSize.height
                )
                return
            }

            let nextSize = naturalSize(of: content)
            if nextSize != measuredSize {
                measuredSize = nextSize
                invalidateIntrinsicContentSize()
            }
            // A label that takes the width of its text is still about to be resized to it.
            line        = renderLine(content, limit: knowsRoom ? widthLimit(of: content) : nil)
            needsLayout = true

            if let previousLine, let line, !isFirstRender, hasPresented, !MotionPreferences.reducesMotion {
                startTransition(
                    from    : previousLine,
                    to      : line,
                    duration: duration
                )
            } else {
                stopDisplayLink()
                rest()
            }
        }

        override func layout() {
            super.layout()
            if pipelineState == nil {
                let height = fallbackView.intrinsicContentSize.height
                fallbackView.frame = CGRect(
                    x     : 0,
                    y     : (bounds.height - height) / 2,
                    width : bounds.width,
                    height: height
                )
                return
            }
            if displayLink == nil, line != nil {
                fitLine()
                rest()
            } else if knowsRoom, let line, let oldLine,
                      [line, oldLine].contains(where: { $0.limit != widthLimit(of: $0.content) }) {
                // What is next to it came or went with the change: both texts go on in the room there is now.
                fitLine()
                self.oldLine = renderLine(oldLine.content, limit: widthLimit(of: oldLine.content))
                layerTransition()
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                stopDisplayLink()
                hasPresented = false
                return
            }
            // The window may have another scale and another appearance than the ones assumed so far.
            restyle()
            if displayLink == nil {
                rest()
            }
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            restyle()
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            restyle()
        }

        /// Draws the same text again for the scale and appearance it is now shown in, if they changed.
        private func restyle() {
            guard line != nil else { return }

            configure(
                runs    : content.runs,
                duration: 0
            )
        }

        private func widthLimit(of content: Content) -> CGFloat? {
            let room = maxWidth ?? bounds.width
            guard room > 1, naturalSize(of: content).width > room + 0.5 else { return nil }
            return room
        }

        /// Truncates the resting text to the current width, or brings it back whole.
        private func fitLine() {
            let limit = widthLimit(of: content)
            guard limit != line?.limit else { return }

            line = renderLine(content, limit: limit)
        }

        /// Draws the current text once, as it stays until the next change.
        private func rest() {
            guard let line else { return }

            oldLine = nil
            layers  = [layer(line, isNew: true)].compactMap { $0 }
            drawFrame(progress: 1)
        }

        /// The glyphs of `line` as the shader takes them. Without a `totalWidth`, that of both
        /// texts, the line rests and is one piece. Glyphs change in the order of their place, so that at any point of the label the
        /// old text is gone by the time the new one is there, however wide their characters are.
        private func layer(
            _ line    : Line,
            isNew     : Bool,
            shared    : Set<Int> = [],
            totalWidth: Int? = nil
        ) -> Layer? {
            let width  = line.texture.width
            let height = Float(line.texture.height)
            let glyphs = totalWidth == nil
                ? [MetalBlurTextGlyph(id: 0, minX: 0, maxX: width)]
                : line.glyphs
            let inset  = Float(Self.outset * currentScale)
            let cells  = glyphs.map { glyph in
                Cell(
                    uvMin   : SIMD2(Float(glyph.minX) / Float(width), 0),
                    uvMax   : SIMD2(Float(glyph.maxX) / Float(width), 1),
                    center  : SIMD2(inset + Float(glyph.midX), inset + height / 2),
                    halfSize: SIMD2(Float(glyph.maxX - glyph.minX) / 2, height / 2),
                    start   : totalWidth.map { Float(glyph.midX / Double($0)) } ?? 0,
                    isShared: totalWidth == nil || shared.contains(glyph.minX) ? 1 : 0
                )
            }
            guard !cells.isEmpty,
                  let buffer = device?.makeBuffer(
                      bytes  : cells,
                      length : MemoryLayout<Cell>.stride * cells.count,
                      options: .storageModeShared
                  ) else { return nil }

            return Layer(
                texture: line.texture,
                cells  : buffer,
                count  : cells.count,
                isNew  : isNew
            )
        }

        /// Covers the label, and all of a longer text that is still leaving it.
        private func updateMetalLayerFrame() {
            let textWidth = CGFloat(layers.map(\.texture.width).max() ?? 0) / currentScale
            let frame     = CGRect(
                x     : 0,
                y     : 0,
                width : displayLink == nil ? bounds.width : max(bounds.width, textWidth),
                height: bounds.height
            )
            .insetBy(dx: -Self.outset, dy: -Self.outset)
            let maxSide          = CGFloat(MetalBlurMorphView.maxTextureSide)
            let nextDrawableSize = CGSize(
                width : min(max(1, (frame.width * currentScale).rounded()), maxSide),
                height: min(max(1, (frame.height * currentScale).rounded()), maxSide)
            )
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            metalLayer.frame         = frame
            metalLayer.contentsScale = currentScale
            if nextDrawableSize != lastDrawableSize {
                metalLayer.drawableSize = nextDrawableSize
                lastDrawableSize        = nextDrawableSize
            }
            CATransaction.commit()
        }

        private func startTransition(
            from old: Line,
            to new  : Line,
            duration: CFTimeInterval
        ) {
            stopDisplayLink()

            oldLine = old
            layerTransition()
            transitionStart    = CACurrentMediaTime()
            transitionDuration = max(duration, 0.12)
            let link           = displayLink(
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

        private func layerTransition() {
            guard let oldLine, let line else { return }

            let shared     = MetalBlurTextGlyph.shared(oldLine.glyphs, line.glyphs)
            let totalWidth = max(oldLine.texture.width, line.texture.width)
            layers = [(oldLine, false), (line, true)].compactMap { line, isNew in
                layer(
                    line,
                    isNew     : isNew,
                    shared    : shared,
                    totalWidth: totalWidth
                )
            }
        }

        private func stopDisplayLink() {
            displayLink?.invalidate()
            displayLink = nil
        }

        @objc
        private func stepDisplayLink(_ link: CADisplayLink) {
            let progress = (link.targetTimestamp - transitionStart) / transitionDuration
            guard progress < 1 else {
                stopDisplayLink()
                fitLine()
                rest()
                return
            }
            drawFrame(progress: Float(max(progress, 0)))
        }

        private func drawFrame(progress: Float) {
            updateMetalLayerFrame()
            guard let pipelineState,
                  let commandQueue,
                  !layers.isEmpty,
                  bounds.width > 0,
                  bounds.height > 0,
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

            encoder.setRenderPipelineState(pipelineState)
            for layer in layers {
                var uniforms = Uniforms(
                    canvas   : SIMD2(Float(drawable.texture.width), Float(drawable.texture.height)),
                    texelSize: SIMD2(1 / Float(layer.texture.width), 1 / Float(layer.texture.height)),
                    progress : progress,
                    window   : Self.glyphWindow,
                    isNew    : layer.isNew ? 1 : 0,
                    scale    : Float(currentScale)
                )
                encoder.setVertexBuffer(layer.cells, offset: 0, index: 0)
                encoder.setVertexBytes(
                    &uniforms,
                    length: MemoryLayout<Uniforms>.stride,
                    index : 1
                )
                encoder.setFragmentTexture(layer.texture, index: 0)
                encoder.drawPrimitives(
                    type         : .triangleStrip,
                    vertexStart  : 0,
                    vertexCount  : 4,
                    instanceCount: layer.count
                )
            }
            encoder.endEncoding()

            commandBuffer.present(drawable)
            commandBuffer.commit()
            hasPresented = window != nil
        }

        private func naturalSize(of content: Content) -> CGSize {
            let size   = attributed(content, limit: nil).size()
            let height = content.runs.map { $0.font.ascender - $0.font.descender }.max() ?? 0
            return CGSize(
                width : ceil(size.width + Self.horizontalBleed),
                height: ceil(max(size.height, height) + Self.verticalBleed)
            )
        }

        /// What is drawn within `limit`. A run by itself is left to be truncated in the middle.
        private func attributed(
            _ content: Content,
            limit    : CGFloat?
        ) -> NSAttributedString {
            let runs      = content.runs
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = limit == nil || runs.count > 1 ? .byClipping : .byTruncatingMiddle
            var texts = runs.map(\.text)
            if let limit, runs.count > 1 {
                texts = MetalBlurTextRun.texts(of: runs, in: limit - Self.horizontalBleed)
            }

            let line = NSMutableAttributedString()
            for (index, text) in texts.enumerated() {
                if runs[index].gap > 0, line.length > 0 {
                    line.addAttribute(
                        .kern,
                        value: runs[index].gap,
                        range: (line.string as NSString).rangeOfComposedCharacterSequence(at: line.length - 1)
                    )
                }
                line.append(
                    NSAttributedString(
                        string    : text,
                        attributes: [
                            .font           : runs[index].font,
                            .foregroundColor: content.colors[index],
                            .paragraphStyle : paragraph,
                        ]
                    )
                )
            }
            return line
        }

        /// The text cut to `limit`, or to what a texture can hold with the room around it. Nil if it is too high for one.
        private func renderLine(
            _ content: Content,
            limit    : CGFloat?
        ) -> Line? {
            let scale       = currentScale
            let naturalSize = naturalSize(of: content)
            let maxSide     = MetalBlurMorphView.maxTextureSide
            let maxWidth    = CGFloat(maxSide) / scale - 2 * Self.outset
            let drawnLimit  = (limit ?? naturalSize.width) > maxWidth ? maxWidth : limit
            let attributed  = attributed(content, limit: drawnLimit)
            let rawHeight   = attributed.size().height
            let logicalSize = CGSize(
                width : drawnLimit ?? naturalSize.width,
                height: naturalSize.height
            )
            let pixelWidth  = max(1, Int((logicalSize.width * scale).rounded(.up)))
            let pixelHeight = max(1, Int((logicalSize.height * scale).rounded(.up)))

            guard max(pixelWidth, pixelHeight) <= maxSide,
                  let device,
                  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data            : nil,
                      width           : pixelWidth,
                      height          : pixelHeight,
                      bitsPerComponent: 8,
                      bytesPerRow     : pixelWidth * 4,
                      space           : colorSpace,
                      bitmapInfo      : CGBitmapInfo.byteOrder32Little.rawValue
                          | CGImageAlphaInfo.premultipliedFirst.rawValue
                  ) else {
                return nil
            }

            context.clear(
                CGRect(
                    x     : 0,
                    y     : 0,
                    width : pixelWidth,
                    height: pixelHeight
                )
            )
            context.scaleBy(
                x: scale,
                y: scale
            )

            let graphicsContext = NSGraphicsContext(
                cgContext: context,
                flipped  : false
            )
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = graphicsContext
            attributed.draw(
                in: NSRect(
                    x     : 0,
                    y     : (logicalSize.height - rawHeight) / 2,
                    width : logicalSize.width,
                    height: rawHeight
                )
            )
            NSGraphicsContext.restoreGraphicsState()

            guard let data = context.data else {
                return nil
            }

            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm,
                width      : pixelWidth,
                height     : pixelHeight,
                mipmapped  : false
            )
            descriptor.usage = [.shaderRead]

            guard let texture = device.makeTexture(descriptor: descriptor) else {
                return nil
            }
            texture.replace(
                region     : MTLRegionMake2D(0, 0, pixelWidth, pixelHeight),
                mipmapLevel: 0,
                withBytes  : data,
                bytesPerRow: pixelWidth * 4
            )
            return Line(
                content: content,
                limit  : limit,
                texture: texture,
                glyphs : MetalBlurTextGlyph.glyphs(
                    of   : typesetLine(attributed, limit: content.runs.count > 1 ? nil : drawnLimit),
                    scale: scale,
                    width: pixelWidth
                )
            )
        }

        /// The line as it was drawn, to tell its glyphs apart.
        private func typesetLine(
            _ attributed: NSAttributedString,
            limit       : CGFloat?
        ) -> CTLine {
            let line = CTLineCreateWithAttributedString(attributed)
            guard let limit else { return line }

            let ellipsis = NSAttributedString(
                string    : "\u{2026}",
                attributes: attributed.attributes(at: 0, effectiveRange: nil)
            )
            return CTLineCreateTruncatedLine(
                line,
                limit,
                .middle,
                CTLineCreateWithAttributedString(ellipsis)
            ) ?? line
        }

        private static func makePipeline(device: (any MTLDevice)?) -> (any MTLRenderPipelineState)? {
            guard let device,
                  let library = device.makeDefaultLibrary(),
                  let vertexFunction = library.makeFunction(name: "metalBlurGlyphVertex"),
                  let fragmentFunction = library.makeFunction(name: "metalBlurGlyphFragment") else {
                return nil
            }

            let descriptor                                              = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction                                   = vertexFunction
            descriptor.fragmentFunction                                 = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat                  = .bgra8Unorm
            // Glyphs add up, so one that fades into the same glyph never dims on the way.
            descriptor.colorAttachments[0].isBlendingEnabled            = true
            descriptor.colorAttachments[0].rgbBlendOperation            = .add
            descriptor.colorAttachments[0].alphaBlendOperation          = .add
            descriptor.colorAttachments[0].sourceRGBBlendFactor         = .one
            descriptor.colorAttachments[0].destinationRGBBlendFactor    = .one
            descriptor.colorAttachments[0].sourceAlphaBlendFactor       = .one
            descriptor.colorAttachments[0].destinationAlphaBlendFactor  = .one

            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
    }
}
#endif
