#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Words of a tool line

    /// Turns the words of a tool line into the ones that take their place, with the Metal sweep the app's texts
    /// change with: "Running swift build" blurs into "Ran 1 command".
    func morphLine(from before: CGImage?) {
        endLineMorph()
        guard let before, let after = lineImage(), let frame = linePicture else { return }

        let morph = MetalBlurMorphView(frame: frame)
        addSubview(morph)
        lineMorph                 = morph
        shimmerSummary?.isHidden  = true
        pulsingIcon?.isHidden     = true
        chevron?.alphaValue       = 0
        needsDisplay              = true
        morph.play(from: before, to: after, duration: 0.5) { [weak self, weak morph] in
            guard let self, self.lineMorph === morph else { return }

            self.endLineMorph()
        }
    }

    func endLineMorph() {
        guard let lineMorph else { return }

        lineMorph.stop()
        lineMorph.removeFromSuperview()
        self.lineMorph      = nil
        chevron?.alphaValue = 1
        needsDisplay        = true
        if let row {
            showShimmers(row)
            showPulse(row)
        }
    }

    /// Whether the line is about to say something else on screen, and so has words to turn from.
    func changesLine(to row: PreparedRow) -> Bool {
        guard let old = self.row, old.item.id == row.item.id, old.geometry.rowWidth == row.geometry.rowWidth,
              case .toolRun(_, _, let before, _) = old.item.kind, case .toolRun(_, _, let after, _) = row.item.kind,
              window != nil, !MotionPreferences.reducesMotion
        else { return false }

        return before != after || old.text.blocks.first != row.text.blocks.first
    }

    /// The line as it is drawn now, without the wave over it.
    func lineImage() -> CGImage? {
        guard let row, let frame = linePicture, let header = Self.lineFrame(of: row) else { return nil }

        return image(of: frame) {
            drawLineMarks(row, header: header)
            drawWords(of: 0)
        }
    }

    /// What `body` draws in `frame`, both in the row's own coordinates.
    func image(of frame: CGRect, drawing body: () -> Void) -> CGImage? {
        let scale = window?.backingScaleFactor ?? 2
        guard let context = CGContext(
            data            : nil,
            width           : Int((frame.width * scale).rounded(.up)),
            height          : Int((frame.height * scale).rounded(.up)),
            bitsPerComponent: 8,
            bytesPerRow     : 0,
            space           : CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo      : CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // The row's y axis runs down.
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -frame.minX, y: -frame.minY)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        effectiveAppearance.performAsCurrentDrawingAppearance(body)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    /// The same place whatever the line says: the whole column, as high as the line.
    private var linePicture: CGRect? {
        guard let row, let header = Self.lineFrame(of: row) else { return nil }

        return CGRect(x: header.minX, y: header.minY, width: row.geometry.surface.width, height: header.height)
    }
}
#endif
