#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Links

    /// A link and where each line of it is drawn.
    struct PlacedLink {
        let action: RowAction
        let frames: [CGRect]
    }

    /// The row's links, placed the first time the pointer or the cursor asks: a row that scrolls by never does.
    var links: [PlacedLink] {
        if let placedLinks { return placedLinks }

        let placed = row.map { row in
            RowAction.actions(in: row.text).compactMap { action -> PlacedLink? in
                guard case .openLink(_, let block, let range) = action else { return nil }

                return PlacedLink(action: action, frames: surfaces(of: range, in: block, height: 1.45, outset: 0))
            }
        }
        placedLinks = placed
        return placed ?? []
    }

    func link(at point: CGPoint) -> RowAction? {
        links.first { $0.frames.contains { $0.contains(point) } }?.action
    }

    /// Lights the chip under the pointer, and says where the link goes once the pointer rests.
    func hover(over action: RowAction?) {
        guard action != hoveredLink else { return }

        for link in links where link.action == action || link.action == hoveredLink {
            link.frames.forEach { setNeedsDisplay($0.insetBy(dx: -4, dy: -4)) }
        }
        hoveredLink = action
        guard case .openLink(let destination, _, _)? = action else {
            toolTip = nil
            return
        }
        toolTip = FileReference(destination).map { $0.path + ($0.place ?? "") } ?? destination
    }

    // MARK: Surfaces among words

    /// The grounds of a block's inline code and file chips, under its words.
    func drawInlineSurfaces(of block: PreparedBlock, at index: Int) {
        for surface in block.inlineSurfaces {
            let isHovered: Bool = if surface.isFile, case .openLink(_, index, let range)? = hoveredLink {
                NSIntersectionRange(range, surface.range).length > 0
            } else {
                false
            }
            let strength = (effectiveAppearance.isDark ? 0.1 : 0.07) * (isHovered ? 2 : 1)
            NSColor.labelColor.withAlphaComponent(strength).setFill()
            for frame in surfaces(
                of    : surface.range,
                in    : index,
                height: surface.isFile ? 1.45 : 1.35,
                outset: surface.isFile ? 0 : 2.5
            ) {
                NSBezierPath(cgPath: CoCoRadii.path(frame, radius: surface.isFile ? CoCoRadii.mini : 4.5)).fill()
            }
        }
    }

    /// Where characters `range` of a block are, line by line, each `height` of the text's size tall and centred
    /// on its capitals, whatever the space between lines.
    func surfaces(
        of range : NSRange,
        in block : Int,
        height   : CGFloat,
        outset   : CGFloat
    ) -> [CGRect] {
        guard stacks.indices.contains(block), let (storage, manager, container) = stacks[block],
              range.length > 0, NSMaxRange(range) <= storage.length
        else { return [] }

        let origin = textFrame(of: block).origin
        let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        let font   = style.textFont(ofSize: style.bodyPointSize)
        let height = (style.bodyPointSize * height).rounded()
        var frames: [CGRect] = []
        manager.enumerateLineFragments(forGlyphRange: glyphs) { fragment, _, _, line, _ in
            let part = NSIntersectionRange(line, glyphs)
            guard part.length > 0 else { return }

            let across   = manager.boundingRect(forGlyphRange: part, in: container)
            // The last glyph, as an icon sits off the baseline.
            let baseline = fragment.minY + manager.location(forGlyphAt: NSMaxRange(part) - 1).y
            frames.append(CGRect(
                x     : origin.x + across.minX - outset,
                y     : (origin.y + baseline - font.capHeight / 2 - height / 2).rounded(),
                width : across.width + 2 * outset,
                height: height
            ))
        }
        return frames
    }
}
#endif
