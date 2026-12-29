#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI

/// The light around lines others have just written: a line of neon, and a soft fill under the text as what the search found
/// is.
///
/// Nothing is drawn again while it shines. As it comes and goes only its opacity changes, which costs the app nothing.
@MainActor
final class HunkMarks {

    /// Of the text, on its left, and before the end of the view.
    private static let margins: (left: CGFloat, right: CGFloat) = (7, 8)
    private static let rise = 0.3

    private weak var document: EditorDocument?
    private weak var textView: CodeTextView?
    private var blocks: [EditorHunk.ID: Block] = [:]
    /// What each agent's light looks like in the style the text has.
    private var glows : [ModelProvider?: EditorGlow] = [:]
    private var style : EditorStyle

    init(
        _ document    : EditorDocument,
        under textView: CodeTextView,
        style         : EditorStyle
    ) {
        self.document = document
        self.textView = textView
        self.style    = style
    }

    var isEmpty: Bool { blocks.isEmpty }

    func paint(_ style: EditorStyle) {
        self.style = style
        glows      = [:]
        for (id, block) in blocks {
            if let light = document?.glow.lights[id] { block.paint(glow(of: light.provider)) }
        }
    }

    /// The color of an agent's light where that is most its own.
    func color(of provider: ModelProvider?) -> NSColor {
        glow(of: provider).edge.last.map { NSColor($0) } ?? .controlAccentColor
    }

    /// Has a block around each change that shines, where its lines are by now.
    func arrange() {
        guard let document, let textView else { return }

        let lights = document.glow.lights
        for (id, block) in blocks where lights[id] == nil {
            block.layers.forEach { $0.removeFromSuperlayer() }
            blocks[id] = nil
        }
        guard !lights.isEmpty else { return }

        CATransaction.begin()
        defer { CATransaction.commit() }
        CATransaction.setDisableActions(true)
        let lit = document.hunks.filter { $0.range.length > 0 && lights[$0.id] != nil }
        for hunk in lit {
            // Lines an agent went back to within its own are in the light of those: two would be too much for the code in it.
            let isWithin = lit.contains { $0.range.length > hunk.range.length && $0.range.union(hunk.range) == $0.range }
            guard !isWithin, let light = lights[hunk.id], let frame = frame(of: hunk.range, in: textView) else { continue }

            let block = blocks[hunk.id] ?? Block(glow(of: light.provider))
            if blocks[hunk.id] == nil {
                blocks[hunk.id] = block
                block.layers.forEach { textView.layer?.addSublayer($0) }
                block.show(over: MotionPreferences.reducesMotion ? 0 : Self.rise)
            }
            block.place(frame)
            if light.isFading { block.hide(over: HunkGlow.fade / .seconds(1)) }
        }
    }

    private func glow(of provider: ModelProvider?) -> EditorGlow {
        if let known = glows[provider] { return known }

        let new = EditorThemeMapper.glow(of: provider, for: style.theme, appearance: style.appearance)
        glows[provider] = new
        return new
    }

    /// Around all the rows of some lines, but not the room under the last one.
    private func frame(of range: NSRange, in textView: CodeTextView) -> CGRect? {
        guard let first = textView.layoutManager.textLineForOffset(range.location),
              let last  = textView.layoutManager.textLineForOffset(range.upperBound - 1) else { return nil }

        let left = textView.textInsets.left - Self.margins.left
        return CGRect(
            x     : left,
            y     : first.yPos,
            width : max(textView.bounds.width - left - Self.margins.right, 0),
            height: CodeTextView.end(of: last) - first.yPos
        )
    }

    /// The layers of one light. The fill is behind all else, and what the text view draws in the line of the caret and for a
    /// selection is over it. The line around it is before them, or it would be broken there.
    private final class Block {

        private static let radius: CGFloat = 7

        var layers: [CALayer] { [fill, line] }

        private let fill   = CAGradientLayer()
        private let line   = CALayer()
        /// The line itself, and what shines around it.
        private let edges  : [(layer: CAGradientLayer, width: CGFloat, opacity: Float)] = [
            (CAGradientLayer(), 1.25, 0.95), (CAGradientLayer(), 5, 0.2),
        ]
        private var isGoing = false

        init(_ glow: EditorGlow) {
            fill.zPosition    = -1
            line.zPosition    = 1
            fill.cornerRadius = Self.radius
            fill.cornerCurve  = .continuous
            for (edge, width, opacity) in edges {
                let shape = CAShapeLayer()
                shape.fillColor   = nil
                shape.strokeColor = .black
                shape.lineWidth   = width
                edge.mask         = shape
                edge.opacity      = opacity
                line.addSublayer(edge)
            }
            for gradient in [fill] + edges.map(\.layer) {
                gradient.startPoint = CGPoint(x: 0, y: 0.5)
                gradient.endPoint   = CGPoint(x: 1, y: 0.5)
            }
            paint(glow)
        }

        func paint(_ glow: EditorGlow) {
            fill.colors = glow.fill.map { NSColor($0).cgColor }
            for (edge, _, _) in edges { edge.colors = glow.edge.map { NSColor($0).cgColor } }
        }

        func place(_ frame: CGRect) {
            guard fill.frame != frame else { return }

            fill.frame = frame
            line.frame = frame
            // The widest line is as far out as half of it.
            let out  = edges.map(\.width).max() ?? 0
            let path = CoCoRadii.path(CGRect(origin: CGPoint(x: out, y: out), size: frame.size).insetBy(dx: 0.625, dy: 0.625), radius: Self.radius)
            for (edge, _, _) in edges {
                edge.frame = line.bounds.insetBy(dx: -out, dy: -out)
                edge.mask?.frame = edge.bounds
                (edge.mask as? CAShapeLayer)?.path = path
            }
        }

        func show(over duration: TimeInterval) {
            if duration > 0 { fade(from: 0, to: 1, over: duration, .easeOut) }
        }

        func hide(over duration: TimeInterval) {
            guard !isGoing else { return }

            isGoing = true
            fade(from: fill.presentation()?.opacity ?? 1, to: 0, over: duration, .easeInEaseOut)
        }

        private func fade(from start: Float, to end: Float, over duration: TimeInterval, _ curve: CAMediaTimingFunctionName) {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue      = start
            animation.toValue        = end
            animation.duration       = duration
            animation.timingFunction = CAMediaTimingFunction(name: curve)
            for layer in layers {
                layer.opacity = end
                layer.add(animation, forKey: "fade")
            }
        }
    }
}
#endif
