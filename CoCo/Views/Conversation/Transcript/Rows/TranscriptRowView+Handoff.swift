#if os(macOS)
import AppKit

/// The line that says another agent goes on with the chat: its logo and model between two hairlines.
extension TranscriptRowView {

    /// The colour of the model's name and of the logos beside it.
    static let handoffInk = NSColor.labelColor.withAlphaComponent(0.8)

    func drawHandoff(
        _ handoff: ProviderHandoff,
        of row   : PreparedRow
    ) {
        let mark    = RowGeometry.handoffMark(beside: row.geometry.text)
        let surface = row.geometry.surface
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        for rule in Self.handoffRules(of: row) where rule.width > 0 {
            rule.fill(using: .sourceOver)
        }
        guard handoffSweep == nil, surface.width > 0 else { return }

        Self.logo(of: handoff.to, side: mark.width, color: Self.handoffInk).draw(in: mark)
    }

    /// Plays the change once: the light takes the old logo away, leaves the new one and its words, then runs out
    /// along the hairlines.
    func playHandoff() {
        endHandoff()
        guard let row, case .providerChanged(let handoff) = row.item.kind, window != nil,
              !MotionPreferences.reducesMotion, let words = row.text.blocks.first else { return }

        let mark  = RowGeometry.handoffMark(beside: row.geometry.text)
        let area  = mark.union(row.geometry.text).insetBy(dx: -HandoffSweepView.outset, dy: -HandoffSweepView.outset)
        let rules = Self.handoffRules(of: row)
        let view  = HandoffSweepView(frame: CGRect(x: 0, y: area.minY, width: bounds.width, height: area.height))
        var images: (old: NSImage, new: NSImage, lit: NSImage)?
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let text   = words.attributed(style)
            let accent = TranscriptColors.accent(style.theme)
            let lit    = NSMutableAttributedString(attributedString: text)
            lit.addAttribute(.foregroundColor, value: accent, range: NSRange(location: 0, length: lit.length))
            var name = PreparedBlock(kind: .text)
            name.append(handoff.from.title, role: .caption)
            images = (
                old: Self.handoffImage(handoff.from, name.attributed(style), size: area.size, color: Self.handoffInk, isCentred: true),
                new: Self.handoffImage(handoff.to, text, size: area.size, color: Self.handoffInk),
                lit: Self.handoffImage(handoff.to, lit, size: area.size, color: accent)
            )
        }
        guard let images else { return }

        view.setAccessibilityElement(false)
        addSubview(view)
        handoffSweep = view
        needsDisplay = true
        view.play(
            old  : images.old,
            new  : images.new,
            lit  : images.lit,
            in   : area.minX...area.maxX,
            along: rules.map { $0.minX...max($0.minX, $0.maxX) },
            color: TranscriptColors.accent(style.theme)
        ) { [weak self, weak view] in
            guard let self, let view, self.handoffSweep === view else { return }

            self.endHandoff()
        }
    }

    func endHandoff() {
        guard let handoffSweep else { return }

        handoffSweep.removeFromSuperview()
        self.handoffSweep = nil
        needsDisplay = true
    }

    /// The hairlines before the logo and after the words.
    private static func handoffRules(of row: PreparedRow) -> [CGRect] {
        let gap     : CGFloat = 14
        let surface = row.geometry.surface
        let text    = row.geometry.text
        let start   = RowGeometry.handoffMark(beside: text).minX - gap
        let end     = text.maxX + gap
        let y       = text.midY.rounded(.down)
        return [
            CGRect(x: surface.minX, y: y, width: max(0, start - surface.minX), height: 1),
            CGRect(x: end, y: y, width: max(0, surface.maxX - end), height: 1),
        ]
    }

    /// A logo and the words after it, as the row lays them out, in a picture with room around for the light.
    private static func handoffImage(
        _ provider: ModelProvider,
        _ words   : NSAttributedString,
        size      : CGSize,
        color     : NSColor,
        isCentred : Bool = false
    ) -> NSImage {
        let outset = HandoffSweepView.outset
        let lead   = RowGeometry.handoffLead
        let width  = size.width - 2 * outset - lead
        let stack  = RowPreparation.textStack(words, width: width)
        let used   = stack.1.usedRect(for: stack.2).width
        let start  = isCentred ? ((size.width - lead - used) / 2).rounded() : outset
        let image  = NSImage(size: size)
        image.lockFocusFlipped(true)
        logo(of: provider, side: RowGeometry.handoffMarkSide, color: color).draw(
            in: RowGeometry.handoffMark(
                beside: CGRect(x: start + lead, y: outset, width: width, height: size.height - 2 * outset)
            )
        )
        stack.1.drawGlyphs(
            forGlyphRange: stack.1.glyphRange(for: stack.2),
            at           : CGPoint(x: start + lead, y: outset)
        )
        image.unlockFocus()
        return image
    }

    private static func logo(
        of provider: ModelProvider,
        side       : CGFloat,
        color      : NSColor
    ) -> NSImage {
        let named = provider.assetName.flatMap(NSImage.init(named:))
        guard let source = named ?? NSImage(systemSymbolName: provider.symbolName, accessibilityDescription: nil)
        else { return NSImage() }

        return NSImage(size: CGSize(width: side, height: side), flipped: false) { frame in
            let scale = min(frame.width / max(source.size.width, 1), frame.height / max(source.size.height, 1))
            let size  = CGSize(width: source.size.width * scale, height: source.size.height * scale)
            source.draw(in: CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height))
            if source.isTemplate {
                color.setFill()
                frame.fill(using: .sourceAtop)
            }
            return true
        }
    }
}
#endif
