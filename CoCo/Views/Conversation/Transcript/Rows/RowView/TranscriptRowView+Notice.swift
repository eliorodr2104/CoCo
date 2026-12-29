#if os(macOS)
import AppKit
import QuartzCore

/// The line that says another model goes on: the two names on a quiet ground of their own, and an arrow between them.
extension TranscriptRowView {

    private var isModelChange: Bool { row?.text.blocks.first?.kind == .notice(isChange: true) }

    func drawModelChange() {
        guard isModelChange, let row else { return }

        let pill   = row.geometry.text.insetBy(dx: -12, dy: -5)
        let accent = TranscriptColors.accent(style.theme)
        NSColor.labelColor.withAlphaComponent(0.05).setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        accent.withAlphaComponent(0.35).setStroke()
        let edge = pill.insetBy(dx: 0.5, dy: 0.5)
        NSBezierPath(roundedRect: edge, xRadius: edge.height / 2, yRadius: edge.height / 2).stroke()
        guard changeArrow == nil, let path = arrowPath else { return }

        accent.setStroke()
        let arrow = NSBezierPath(cgPath: path)
        arrow.lineWidth     = Self.arrowWidth
        arrow.lineCapStyle  = .round
        arrow.lineJoinStyle = .round
        arrow.stroke()
    }

    private static let arrowWidth: CGFloat = 1.25

    /// The shaft, then the head, in the place the text keeps for it.
    private var arrowPath: CGPath? {
        guard let block = row?.text.blocks.first, let run = block.runs.first(where: { $0.role == .noticeArrow }),
              let (_, manager, container) = stacks.first ?? nil else { return nil }

        let glyphs = manager.glyphRange(forCharacterRange: run.range, actualCharacterRange: nil)
        let origin = textFrame(of: 0).origin
        let place  = manager.boundingRect(forGlyphRange: glyphs, in: container).offsetBy(dx: origin.x, dy: origin.y)
        let middle = place.midY.rounded() - 0.5
        let (start, end) = (place.midX - 9, place.midX + 9)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: start, y: middle))
        path.addLine(to: CGPoint(x: end, y: middle))
        path.addLines(between: [CGPoint(x: end - 3.5, y: middle - 3.5), CGPoint(x: end, y: middle), CGPoint(x: end - 3.5, y: middle + 3.5)])
        return path
    }

    /// Draws the arrow from the old model to the new one, once, as the line comes in.
    func playModelChange() {
        endModelChange()
        guard isModelChange, window != nil, !MotionPreferences.reducesMotion, let path = arrowPath, let layer else { return }

        let arrow = CAShapeLayer()
        arrow.path          = path
        arrow.fillColor     = nil
        arrow.lineWidth     = Self.arrowWidth
        arrow.lineCap       = .round
        arrow.lineJoin      = .round
        arrow.contentsScale = window?.backingScaleFactor ?? 2
        effectiveAppearance.performAsCurrentDrawingAppearance {
            arrow.strokeColor = TranscriptColors.accent(style.theme).cgColor
        }
        layer.addSublayer(arrow)
        changeArrow  = arrow
        needsDisplay = true
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak arrow] in
            MainActor.assumeIsolated {
                guard let self, let arrow, self.changeArrow === arrow else { return }

                self.endModelChange()
            }
        }
        let grow = CABasicAnimation(keyPath: "strokeEnd")
        grow.fromValue      = 0
        grow.toValue        = 1
        grow.duration       = 0.5
        grow.beginTime      = arrow.convertTime(CACurrentMediaTime(), from: nil) + 0.12
        grow.fillMode       = .backwards
        grow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        arrow.add(grow, forKey: "grow")
        CATransaction.commit()
    }

    func endModelChange() {
        guard let changeArrow else { return }

        changeArrow.removeFromSuperlayer()
        self.changeArrow = nil
        needsDisplay = true
    }
}
#endif
