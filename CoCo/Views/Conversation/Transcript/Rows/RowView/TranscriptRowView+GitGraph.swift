#if os(macOS)
import AppKit
import SwiftUI

extension TranscriptRowView {

    /// The dots of a history's commits and the lines between them, beside their words. A commit no remote has is
    /// a ring, and the one the worktree stands on has a halo.
    func drawGraph(_ graph: GitGraph, at index: Int) {
        let middles = middles(ofBlock: index)
        guard middles.count >= graph.rows.count else { return }

        let origin = textFrame(of: index).origin
        // The branch of the commit under the pointer stands out from the others.
        let lit    = litCommit.flatMap { $0.block == index ? $0.row : nil }
        let branch = lit.map { (lane: graph.rows[$0].lane, rows: graph.branch(of: $0)) }
        func x(_ lane: Int) -> CGFloat { origin.x + GitGraphMetrics.x(of: lane) }
        for (row, middle) in zip(graph.rows.indices, middles) {
            let isLast = row == graph.rows.count - 1
            for edge in graph.rows[row].edges {
                let isLit = branch.map { $0.lane == edge.lane && $0.rows.contains(row) } ?? false
                drawLine(
                    of      : edge,
                    from    : CGPoint(x: x(edge.from), y: middle),
                    to      : CGPoint(x: x(edge.to), y: isLast ? middle + GitGraphMetrics.tail : middles[row + 1]),
                    width   : isLit ? 2.25 : 1.5,
                    alpha   : isLit ? 1 : (isLast ? 0.45 : 0.7) * (branch == nil ? 1 : 0.5),
                    // It goes on in commits that are not shown.
                    isDashed: isLast
                )
            }
        }
        for (row, middle) in zip(graph.rows, middles) {
            drawDot(at: CGPoint(x: x(row.lane), y: middle), color: color(of: row.lane), isRing: row.commit.isUnpushed, hasHalo: row.commit.isHead)
        }
        // The last line says what a ring is.
        if graph.hasUnpushed, middles.count > graph.rows.count {
            drawDot(at: CGPoint(x: x(0), y: middles[graph.rows.count]), color: TranscriptColors.quoteText, isRing: true, hasHalo: false)
        }
    }

    /// From the one branch's colour to the other's, along the whole of it.
    private func drawLine(of edge: GitGraph.Edge, from start: CGPoint, to end: CGPoint, width: CGFloat, alpha: CGFloat, isDashed: Bool) {
        let colors = TranscriptColors.lanes(from: edge.from, to: edge.to, theme: style.theme).map { NSColor($0).cgColor }
        guard let context = NSGraphicsContext.current?.cgContext, let first = colors.first else { return }

        context.saveGState()
        context.setAlpha(alpha)
        context.setLineWidth(width)
        if isDashed { context.setLineDash(phase: 0, lengths: [2, 3]) }
        context.addPath(GitGraphMetrics.line(from: start, to: end))
        if colors.count > 1, let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil) {
            context.replacePathWithStrokedPath()
            context.clip()
            context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            context.setStrokeColor(first)
            context.strokePath()
        }
        context.restoreGState()
    }

    // MARK: Pointer

    struct LitCommit: Equatable {
        let block: Int
        let row  : Int
    }

    /// The commit whose dot is at `point`, or level with it among the lanes, so none has to be aimed at.
    func commit(at point: CGPoint) -> LitCommit? {
        guard let row, let block = row.text.blocks.indices.first(where: { row.text.blocks[$0].graph != nil && row.geometry.blocks[$0].contains(point) }),
              let graph = row.text.blocks[block].graph, point.x < textFrame(of: block).minX + GitGraphMetrics.indent(graph) - 4 else { return nil }

        return zip(graph.rows.indices, middles(ofBlock: block))
            .first { abs($0.1 - point.y) <= Self.commitHeight / 2 }
            .map { LitCommit(block: block, row: $0.0) }
    }

    private static let commitHeight: CGFloat = 24

    /// Lights the commit under the pointer in place of the one it left.
    func lightCommit(insteadOf left: LitCommit?) {
        nodeLight?.leave()
        nodeLight = nil
        commitShimmer?.isHidden = true
        for block in Set([left?.block, litCommit?.block].compactMap(\.self)) where row?.geometry.blocks.indices.contains(block) == true {
            row.map { setNeedsDisplay($0.geometry.blocks[block]) }
        }
        guard let litCommit, let row, let graph = row.text.blocks[litCommit.block].graph, let layer else { return }

        let commit = graph.rows[litCommit.row]
        let middle = middles(ofBlock: litCommit.block)[litCommit.row]
        let origin = textFrame(of: litCommit.block).minX
        shimmer(over: litCommit, indent: GitGraphMetrics.indent(graph), color: color(of: commit.lane))
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let light = GitNodeLight(
                middle: CGPoint(x: origin + GitGraphMetrics.x(of: commit.lane), y: middle),
                color : color(of: commit.lane).usingColorSpace(.sRGB) ?? .controlAccentColor,
                ground: TranscriptColors.codeSurface(style.theme),
                isRing: commit.commit.isUnpushed,
                scale : window?.backingScaleFactor ?? 2
            )
            layer.addSublayer(light)
            nodeLight = light
        }
    }

    /// The wave of a running line, over the commit's words.
    private func shimmer(over commit: LitCommit, indent: CGFloat, color: NSColor) {
        guard let (storage, manager, _) = stacks[commit.block] else { return }

        let text  = storage.string as NSString
        var range = text.lineRange(for: NSRange(location: 0, length: 0))
        for _ in 0 ..< commit.row { range = text.lineRange(for: NSRange(location: NSMaxRange(range), length: 0)) }
        let glyph = manager.glyphIndexForCharacter(at: range.location)
        let line  = manager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
        let words = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        if words.string.hasSuffix("\n") { words.deleteCharacters(in: NSRange(location: words.length - 1, length: 1)) }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        words.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: words.length))

        let view = commitShimmer ?? ShimmerTextView()
        if commitShimmer == nil {
            commitShimmer = view
            view.staysLit = true
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        let origin = textFrame(of: commit.block).origin
        view.frame = CGRect(x: origin.x + indent, y: origin.y + line.minY, width: (line.maxX - indent).rounded(.up) + 1, height: line.height)
        view.isHidden = false
        // From its start on each commit.
        view.stop()
        view.configure(text: words, color: color)
    }

    /// The middle of each line of a block's words.
    private func middles(ofBlock index: Int) -> [CGFloat] {
        guard stacks.indices.contains(index), let (storage, manager, _) = stacks[index] else { return [] }

        let top    = textFrame(of: index).minY
        let height = style.textFont(ofSize: style.toolPointSize).capHeight
        let text   = storage.string as NSString
        var middles: [CGFloat] = []
        var start  = 0
        while start < text.length {
            let glyph = manager.glyphIndexForCharacter(at: start)
            let line  = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            middles.append(top + line.minY + manager.location(forGlyphAt: glyph).y - height / 2)
            start = NSMaxRange(text.lineRange(for: NSRange(location: start, length: 0)))
        }
        return middles
    }

    private func drawDot(at center: CGPoint, color: NSColor, isRing: Bool, hasHalo: Bool) {
        func circle(_ radius: CGFloat) -> NSBezierPath {
            NSBezierPath(ovalIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }
        let radius = GitGraphMetrics.dot
        // The box's own ground, so no line shows through or touches the dot.
        TranscriptColors.codeSurface(style.theme).setFill()
        circle(radius + 1.5).fill()
        if hasHalo {
            color.withAlphaComponent(0.28).setFill()
            circle(radius + 3).fill()
        }
        if isRing {
            TranscriptColors.codeSurface(style.theme).setFill()
            circle(radius).fill()
            color.setStroke()
            let ring = circle(radius - 0.75)
            ring.lineWidth = 1.5
            ring.stroke()
        } else {
            color.setFill()
            circle(radius).fill()
        }
    }

    private func color(of lane: Int) -> NSColor {
        TranscriptColors.lane(lane, theme: style.theme)
    }
}
#endif
