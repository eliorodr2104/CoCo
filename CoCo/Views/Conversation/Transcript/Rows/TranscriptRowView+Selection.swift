#if os(macOS)
import AppKit

extension TranscriptRowView {

    /// What a selection of `range` fills, line by line, kept within the blocks' frames.
    func selectionRects(of range: NSRange) -> [CGRect] {
        guard let row else { return [] }

        return row.geometry.blocks.indices.flatMap { selectionRects(of: range, inBlock: $0) }
    }

    func selectionRects(of range: NSRange, inBlock block: Int) -> [CGRect] {
        guard let row, stacks.indices.contains(block), let (_, manager, container) = stacks[block] else { return [] }

        let local = NSIntersectionRange(range, ranges[block])
        guard local.length > 0 else { return [] }

        let characters = NSRange(location: local.location - ranges[block].location, length: local.length)
        let glyphs     = manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
        let text       = row.geometry.blockTexts[block]
        let clip       = row.geometry.blocks[block]
        var rects: [CGRect] = []
        manager.enumerateEnclosingRects(
            forGlyphRange             : glyphs,
            withinSelectedGlyphRange  : NSRange(location: NSNotFound, length: 0),
            in                        : container
        ) { rect, _ in
            rects.append(rect.offsetBy(dx: text.minX, dy: text.minY).intersection(clip))
        }
        return rects
    }

    /// The first words of `range`, each where it stands in the row if that is in `lines`.
    func words(of range: NSRange, in lines: [CGRect]) -> [QuoteWord] {
        guard let row else { return [] }

        let text  = (row.text.string as NSString).substring(with: range)
        return QuoteWord.words(in: text).map { word in
            let place = NSRange(location: word.range.location + range.location, length: word.range.length)
            let line  = line(of: place)
            let seen  = line.map { line in lines.contains { $0.insetBy(dx: -1, dy: -1).contains(CGPoint(x: line.frame.midX, y: line.frame.midY)) } }
            return QuoteWord(
                text : word.text,
                range: line?.range ?? place,
                frame: seen == true ? line?.frame ?? .null : .null
            )
        }
    }

    /// What of `range` is on the line it starts on, from its ascenders to its descenders.
    private func line(of range: NSRange) -> (range: NSRange, frame: CGRect)? {
        guard let row, let block = ranges.firstIndex(where: { NSLocationInRange(range.location, $0) }),
              let (storage, manager, container) = stacks[block]
        else { return nil }

        let start = ranges[block].location
        let local = NSRange(location: range.location - start, length: range.length)
        guard NSMaxRange(local) <= storage.length,
              let font = storage.attribute(.font, at: local.location, effectiveRange: nil) as? NSFont
        else { return nil }

        var glyphs = manager.glyphRange(forCharacterRange: local, actualCharacterRange: nil)
        var line   = NSRange()
        let top    = manager.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: &line).minY
        glyphs     = NSIntersectionRange(glyphs, line)
        let across = manager.boundingRect(forGlyphRange: glyphs, in: container)
        let origin = row.geometry.blockTexts[block].origin
        let shown  = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        return (
            NSRange(location: shown.location + start, length: shown.length),
            CGRect(
                x     : origin.x + across.minX,
                y     : origin.y + top + manager.location(forGlyphAt: glyphs.location).y - font.ascender,
                width : across.width,
                height: font.ascender - font.descender
            )
        )
    }

    /// The glyphs of `ranges` and nothing else of what is in `area`.
    func glyphs(of ranges: [NSRange], in area: CGRect) -> CGImage? {
        let scale = window?.backingScaleFactor ?? 2
        guard let row, let context = QuoteLiftRenderer.context(
            width : Int((area.width * scale).rounded()),
            height: Int((area.height * scale).rounded())
        ) else { return nil }

        // Points down from the top of `area`, as in the row.
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            forEachStack(of: ranges) { block, stack, characters in
                let manager = stack.1
                manager.drawGlyphs(
                    forGlyphRange: manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil),
                    at           : row.geometry.blockTexts[block].origin
                )
            }
        }
        return context.makeImage()
    }

    /// Leaves out the glyphs of `ranges`, but not their place, until `returnGlyphs`.
    func takeGlyphs(of ranges: [NSRange]) {
        returnGlyphs()
        let ghost = QuoteGhostView()
        forEachStack(of: ranges) { _, stack, characters in
            ghost.take(characters, of: stack.0)
        }
        addSubview(ghost)
        needsDisplay = true
    }

    /// What stands in for the glyphs that were taken, while they were.
    var ghost: QuoteGhostView? {
        subviews.lazy.compactMap { $0 as? QuoteGhostView }.first
    }

    func returnGlyphs() {
        guard let ghost else { return }

        ghost.giveBack()
        ghost.removeFromSuperview()
        needsDisplay = true
    }

    private func forEachStack(
        of ranges: [NSRange],
        _ body   : (_ block: Int, _ stack: TextStack, _ characters: NSRange) -> Void
    ) {
        for range in ranges {
            for block in stacks.indices {
                guard let stack = stacks[block] else { continue }

                let local = NSIntersectionRange(range, self.ranges[block])
                guard local.length > 0 else { continue }

                body(block, stack, NSRange(location: local.location - self.ranges[block].location, length: local.length))
            }
        }
    }

    /// The row as it is drawn with `range` selected, clear outside `lines`.
    func picture(of range: NSRange, in lines: [CGRect]) -> NSImage? {
        let bounds = lines.reduce(CGRect.null) { $0.union($1) }
        guard let drawn = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }

        // Nothing renders in between: the selection is as it was before this pass ends.
        let shown = selection
        selection = range
        cacheDisplay(in: bounds, to: drawn)
        selection = shown
        // It counts as drawn now, though not on screen.
        needsDisplay = true

        let image = NSImage(size: bounds.size)
        image.addRepresentation(drawn)
        return NSImage(size: bounds.size, flipped: true) { _ in
            NSBezierPath.clip(to: lines.map { $0.offsetBy(dx: -bounds.minX, dy: -bounds.minY) })
            image.draw(in: CGRect(origin: .zero, size: bounds.size), from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
            return true
        }
    }
}

private extension NSBezierPath {

    static func clip(to rects: [CGRect]) {
        let path = NSBezierPath()
        rects.forEach(path.appendRect)
        path.addClip()
    }
}
#endif
