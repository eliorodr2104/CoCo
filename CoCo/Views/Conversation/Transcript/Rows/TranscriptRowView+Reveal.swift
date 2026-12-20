#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Words arriving

    /// Fades the row's words in from character `start` of its text on, each from transparent,
    /// blurred and a little low, one after another (`WordReveal`), as a reply arrives. The words are not drawn by the row until they are all in. Nothing plays under
    /// Reduce Motion, for a row that is not on screen, or past `WordReveal.wordLimit` words.
    func revealWords(from start: Int) {
        guard !MotionPreferences.reducesMotion, window != nil, let row else { return }

        let words = wordFrames(of: row, from: start)
        guard !words.isEmpty, words.count <= WordReveal.wordLimit, let picture = textPicture(of: row) else { return }

        let reveal = WordReveal(frame: bounds)
        addSubview(reveal)
        reveals.append(reveal)
        veiledFrom   = min(veiledFrom ?? start, start)
        needsDisplay = true
        reveal.play(
            words,
            in: picture
        ) { [weak self, weak reveal] in
            guard let self, let reveal else { return }

            reveal.removeFromSuperview()
            reveals.removeAll { $0 === reveal }
            if reveals.isEmpty {
                veiledFrom   = nil
                needsDisplay = true
            }
        }
    }

    /// Ends every reveal at once, as the view takes another row.
    func endReveals() {
        reveals.forEach { $0.removeFromSuperview() }
        reveals    = []
        veiledFrom = nil
    }

    /// Captures the row's current visual content inside its surface rect for a blur-morph transition.
    func captureDocumentImage() -> CGImage? {
        guard let row,
              RowGeometry.shape(of: row.item.kind) == .document,
              !row.geometry.surface.isEmpty else { return nil }

        let rect = row.geometry.surface.intersection(bounds)
        guard !rect.isEmpty,
              let bitmap = bitmapImageRepForCachingDisplay(in: rect) else { return nil }

        let previous = isMorphing
        isMorphing = false
        cacheDisplay(in: rect, to: bitmap)
        isMorphing = previous
        return bitmap.cgImage
    }

    /// Plays the Metal blur-morph sweep over a finished assistant reply, fading from `previousImage`
    /// (or transparent blur if nil) into the row's final rendered content.
    func playBlurMorph(
        from previousImage: CGImage?,
        duration          : CFTimeInterval = 0.64
    ) {
        endBlurMorph()
        guard !MotionPreferences.reducesMotion,
              window != nil,
              let row,
              RowGeometry.shape(of: row.item.kind) == .document,
              let finalImage = captureDocumentImage() else { return }

        let rect = row.geometry.surface.intersection(bounds)
        guard !rect.isEmpty else { return }

        let morph = MetalBlurMorphView(frame: rect)
        addSubview(morph)
        blurMorph    = morph
        isMorphing   = true
        needsDisplay = true

        morph.play(
            from    : previousImage,
            to      : finalImage,
            duration: duration
        ) { [weak self, weak morph] in
            guard let self, self.blurMorph === morph else { return }

            self.endBlurMorph()
        }
    }

    /// Cancels any active Metal blur-morph overlay and reveals the native row text immediately.
    func endBlurMorph() {
        blurMorph?.stop()
        blurMorph?.removeFromSuperview()
        blurMorph = nil
        if isMorphing {
            isMorphing   = false
            needsDisplay = true
        }
    }

    /// The glyphs of block `index` the row draws: all of `glyphs` but the words still arriving.
    func unveiledGlyphs(
        of index : Int,
        in glyphs: NSRange
    ) -> NSRange {
        guard let veiledFrom, ranges.indices.contains(index), let (_, manager, _) = stacks[index] else { return glyphs }

        let shown = max(0, min(ranges[index].length, veiledFrom - ranges[index].location))
        return manager.glyphRange(
            forCharacterRange   : NSRange(location: 0, length: shown),
            actualCharacterRange: nil
        )
    }

    /// The frame of each word of `row`'s text from character `start` on: each run of characters
    /// between spaces, as its block lays it out.
    private func wordFrames(
        of row    : PreparedRow,
        from start: Int
    ) -> [CGRect] {
        var frames: [CGRect] = []
        let blank = CharacterSet.whitespacesAndNewlines
        for (index, range) in ranges.enumerated() where NSMaxRange(range) > start && row.geometry.blockTexts.indices.contains(index) {
            guard let (storage, manager, container) = stacks[index] else { continue }

            let origin = row.geometry.blockTexts[index].origin
            let text   = storage.string as NSString
            var word: Int?
            for offset in max(0, start - range.location)...text.length {
                let isBlank = offset == text.length || UnicodeScalar(text.character(at: offset)).map(blank.contains) ?? false
                if !isBlank, word == nil { word = offset }
                guard isBlank, let first = word else { continue }

                word = nil
                let glyphs = manager.glyphRange(
                    forCharacterRange   : NSRange(location: first, length: offset - first),
                    actualCharacterRange: nil
                )
                frames.append(manager.boundingRect(forGlyphRange: glyphs, in: container).offsetBy(dx: origin.x, dy: origin.y))
            }
        }
        return frames
    }

    /// The row's text alone, every word drawn, on a clear picture of the row's size.
    private func textPicture(of row: PreparedRow) -> CGImage? {
        guard let bitmap = bitmapImageRepForCachingDisplay(in: bounds),
              let drawing = NSGraphicsContext(bitmapImageRep: bitmap)
        else { return nil }

        let context = drawing.cgContext
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            for (index, stack) in stacks.enumerated() where row.geometry.blockTexts.indices.contains(index) {
                guard let (_, manager, container) = stack else { continue }

                manager.drawGlyphs(
                    forGlyphRange: manager.glyphRange(for: container),
                    at           : row.geometry.blockTexts[index].origin
                )
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.cgImage
    }
}
#endif
