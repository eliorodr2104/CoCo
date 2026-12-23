#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Words arriving

    /// Uncovers what a growing answer gained since `previous`, in its place (`ArrivalFadeView`). Nothing plays under Reduce Motion or for a row that is not on screen.
    func fadeInArrival(after previous: PreparedRow) {
        guard !MotionPreferences.reducesMotion, window != nil, let row,
              let start = Self.arrival(from: previous.text, to: row.text)
        else { return }

        let lines = arrivedLines(of: row, from: start)
        let area  = lines.reduce(CGRect.null) { $0.union($1) }
        guard !lines.isEmpty, lines.count <= ArrivalFadeView.lineLimit, !area.isEmpty else { return }

        let view = ArrivalFadeView(frame: area)
        addSubview(view)
        view.play(
            lines.map { $0.offsetBy(dx: -area.minX, dy: -area.minY) },
            ground: NSColor(named: style.theme.groundColorName) ?? .textBackgroundColor
        )
    }

    /// Shows at once whatever was still being uncovered.
    func endArrivals() {
        for case let view as ArrivalFadeView in subviews { view.removeFromSuperview() }
    }

    /// Where `new` starts to differ from `old`: the block, and the character in it. Nil when it only lost text.
    nonisolated static func arrival(
        from old: PreparedText,
        to new  : PreparedText
    ) -> (block: Int, offset: Int)? {
        guard let block = new.blocks.indices.first(where: { !old.blocks.indices.contains($0) || old.blocks[$0] != new.blocks[$0] })
        else { return nil }
        guard old.blocks.indices.contains(block), old.blocks[block].kind == new.blocks[block].kind else { return (block, 0) }

        let shared = zip(old.blocks[block].string.utf16, new.blocks[block].string.utf16).prefix { $0 == $1 }.count
        return shared < new.blocks[block].length ? (block, shared) : nil
    }

    /// The lines of the row's text from `start` on, the first one from its first new character. A block with a
    /// box or columns counts as one.
    private func arrivedLines(
        of row    : PreparedRow,
        from start: (block: Int, offset: Int)
    ) -> [CGRect] {
        var lines: [CGRect] = []
        for index in row.text.blocks.indices.dropFirst(start.block) where lines.count <= ArrivalFadeView.lineLimit {
            switch row.text.blocks[index].kind {
            case .text, .heading, .quote, .code(_, _, false):
                guard let (storage, manager, _) = stacks[index] else { continue }

                let first  = index == start.block ? start.offset : 0
                let origin = textFrame(of: index).origin
                let glyphs = manager.glyphRange(
                    forCharacterRange   : NSRange(location: first, length: storage.length - first),
                    actualCharacterRange: nil
                )
                manager.enumerateLineFragments(forGlyphRange: glyphs) { fragment, used, _, line, _ in
                    let left = line.location < glyphs.location
                        ? fragment.minX + manager.location(forGlyphAt: glyphs.location).x
                        : used.minX
                    // A file's chip is a little taller than its line.
                    lines.append(CGRect(
                        x     : origin.x + left - 1,
                        y     : origin.y + fragment.minY - 3,
                        width : max(1, used.maxX - left + 4),
                        height: fragment.height + 6
                    ))
                }
            default:
                lines.append(row.geometry.blocks[index])
            }
        }
        return lines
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
        endArrivals()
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
}
#endif
