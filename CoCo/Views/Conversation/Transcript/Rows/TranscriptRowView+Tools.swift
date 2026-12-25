#if os(macOS)
import AppKit
import SwiftUI

extension TranscriptRowView {

    // MARK: Tool line

    /// A tool line, or the line of an answered request: no box, just its icon in the text's own margin, its words,
    /// and its time at the column's end. With the line open a thread runs down from the icon through the steps.
    func drawToolLine(_ row: PreparedRow, header: CGRect) {
        let around = NSBezierPath(cgPath: CoCoRadii.path(
            header.insetBy(dx: -ToolLineMetrics.outset, dy: 0),
            radius: CoCoRadii.control
        ))
        failures(in: row, header: header).forEach(drawFailure)
        if isHoveringLine {
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
            around.fill()
        }
        if isOutlined { strokeFocus(around) }
        drawThread(row, from: header)
        if lineMorph == nil { drawLineMarks(row, header: header) }
    }

    /// Where the row says that something failed: all of it when its one step did, or each step that did, down to
    /// the end of what is under it.
    func failures(in row: PreparedRow, header: CGRect) -> [CGRect] {
        guard case .toolRun(let steps, _, _, _) = row.item.kind, steps.contains(where: { $0.state == .failed }) else { return [] }

        let blocks = Array(zip(row.text.blocks, row.geometry.blocks))
        let column = row.geometry.surface
        func band(from top: CGFloat, to bottom: CGFloat) -> CGRect {
            CGRect(x: column.minX, y: top, width: column.width, height: bottom - top).insetBy(dx: -ToolLineMetrics.outset, dy: 0)
        }
        if steps.allSatisfy({ $0.state == .failed }), steps.count == 1 || blocks.count == 1 {
            // With boxes in it, a little room under the last.
            return [band(from: header.minY, to: blocks.count == 1 ? header.maxY : row.geometry.surface.maxY)]
        }
        return steps.indices.filter { steps[$0].state == .failed }.compactMap { step in
            let own = blocks.filter { $0.0.kind.step == step }.map(\.1)
            guard let first = own.first, let last = own.last else { return nil }

            return band(from: first.minY, to: last.maxY + (own.count == 1 ? 0 : ToolLineMetrics.outset))
        }
    }

    /// A quiet red ground with a bar at its start.
    private func drawFailure(in band: CGRect) {
        let path = NSBezierPath(cgPath: CoCoRadii.path(band, radius: CoCoRadii.control))
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        TranscriptColors.failureSurface.setFill()
        band.fill(using: .sourceOver)
        TranscriptColors.alert.setFill()
        CGRect(x: band.minX, y: band.minY, width: ToolLineMetrics.failureBar, height: band.height).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// The line that ties the steps together, broken around each icon, down to the end of what the last one printed.
    private func drawThread(_ row: PreparedRow, from header: CGRect) {
        guard case .toolRun = row.item.kind, row.text.blocks.count > 1 else { return }

        let steps = zip(row.text.blocks, row.geometry.blocks).dropFirst()
        var top   = header.midY + ToolLineMetrics.icon / 2
        NSColor.labelColor.withAlphaComponent(0.14).setFill()
        func draw(to bottom: CGFloat) {
            guard bottom > top else { return }

            NSRect(x: header.minX + ToolLineMetrics.icon / 2 - 0.5, y: top, width: 1, height: bottom - top).fill(using: .sourceOver)
        }
        for (block, frame) in steps {
            if case .toolStep = block.kind {
                let icon = ToolLineMetrics.icon(in: stepLine(in: frame))
                draw(to: icon.minY)
                top = icon.maxY
            } else {
                draw(to: frame.maxY)
                top = frame.maxY
            }
        }
    }

    // MARK: Boxes

    /// The ground of a box: the code blocks' own, which on a failed line's red still reads as theirs.
    func drawBox(_ box: CGRect, isHeld: Bool) {
        TranscriptColors.codeSurface(style.theme).setFill()
        NSBezierPath(cgPath: CoCoRadii.path(box, radius: ToolLineMetrics.boxRadius)).fill()
        if isHeld { strokeHeld(box, radius: ToolLineMetrics.boxRadius) }
    }

    /// Whether the message being written has the box at `index` already.
    func isHeld(_ index: Int, of row: PreparedRow) -> Bool {
        !heldPieces.isEmpty && row.piece(ofBlock: index).map { piece in heldPieces.contains(where: piece.isSame) } ?? false
    }

    /// A thin line of the accent around what the message has already.
    func strokeHeld(_ box: CGRect, radius: CGFloat) {
        TranscriptColors.accent(style.theme).withAlphaComponent(0.55).setStroke()
        NSBezierPath(cgPath: CoCoRadii.path(box.insetBy(dx: 0.5, dy: 0.5), radius: radius)).stroke()
    }

    /// The box of what came of a step, whose parts are the blocks from its header at `index` on, parted by
    /// hairlines.
    func drawOutcome(from index: Int, of row: PreparedRow) {
        let parts = Self.outcome(from: index, of: row).map { ToolLineMetrics.box(in: row.geometry.blocks[$0]) }
        drawBox(parts.reduce(CGRect.null) { $0.union($1) }, isHeld: isHeld(index, of: row))
        NSColor.labelColor.withAlphaComponent(0.08).setFill()
        for part in parts.dropFirst() {
            NSRect(x: part.minX, y: part.minY.rounded(), width: part.width, height: 1).fill(using: .sourceOver)
        }
    }

    /// The blocks of the box whose header is at `index`.
    static func outcome(from index: Int, of row: PreparedRow) -> [Int] {
        [index] + row.text.blocks.indices.dropFirst(index + 1).prefix { place in
            row.text.blocks[place].kind.isOutcome && row.text.blocks[place].kind.step == row.text.blocks[index].kind.step
        }
    }

    /// All of the box, code or a tool's, that the block at `index` is the start of.
    static func box(at index: Int, of row: PreparedRow) -> CGRect {
        switch row.text.blocks[index].kind {
        case .toolCommand: ToolLineMetrics.box(in: row.geometry.blocks[index])
        case .toolHeader:  outcome(from: index, of: row).map { ToolLineMetrics.box(in: row.geometry.blocks[$0]) }.reduce(.null) { $0.union($1) }
        default:           row.geometry.blocks[index]
        }
    }

    /// The line's icon and time.
    func drawLineMarks(_ row: PreparedRow, header: CGRect) {
        let icon = ToolLineMetrics.icon(in: header)
        switch row.item.kind {
        case .toolRun(let steps, _, let ending, let duration):
            let hasFailed = ending != nil && !steps.isEmpty && steps.allSatisfy { $0.state == .failed }
            if pulsingIcon?.isHidden != false || lineMorph != nil {
                draw(
                    symbol: Self.symbolName(of: steps, ending: ending),
                    size  : 12.5,
                    weight: .medium,
                    color : hasFailed ? TranscriptColors.alert : ending == nil ? TranscriptColors.accent(style.theme) : Self.iconColor,
                    in    : icon
                )
            }
            if ending != nil { drawTime(duration, in: header) }
        case .agentInteraction(let interaction):
            let color: NSColor = switch interaction.resolution {
            case .approved, .answered: .systemGreen
            case .denied:              .systemRed
            case .cancelled, nil:      .secondaryLabelColor
            }
            draw(symbol: interaction.compactSymbolName, size: 12.5, weight: .medium, color: color, in: icon)
        case .thinking:
            // `showPulse` draws it.
            break
        default:
            break
        }
    }

    func drawToolStep(_ index: Int, of row: PreparedRow, in frame: CGRect) {
        guard case .toolRun(let steps, _, _, _) = row.item.kind, steps.indices.contains(index) else { return }
        let step = steps[index]
        let line = stepLine(in: frame)
        draw(
            symbol: step.symbolName,
            size  : 11,
            weight: .regular,
            color : step.state == .running ? TranscriptColors.accent(style.theme) : step.state == .failed ? TranscriptColors.alert : Self.iconColor,
            in    : ToolLineMetrics.icon(in: line)
        )
        drawTime(step.duration, in: CGRect(x: line.minX, y: line.minY, width: row.geometry.surface.width, height: line.height))
    }

    /// The first line of a step: a thought takes several, and its icon stays by the first.
    private func stepLine(in frame: CGRect) -> CGRect {
        let font = style.textFont(ofSize: style.toolPointSize)
        let line = (font.ascender - font.descender + font.leading).rounded(.up) + 2 * ToolLineMetrics.stepVertical
        return CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: min(frame.height, line))
    }

    /// The time a step took, at the end of `line`, in one column with every other time. A moment is no news.
    private func drawTime(_ duration: TimeInterval?, in line: CGRect) {
        guard let duration, duration >= 1 else { return }

        let time = NSAttributedString(
            string    : TranscriptWording.duration(duration),
            attributes: [
                .font           : NSFont.monospacedDigitSystemFont(ofSize: style.toolPointSize - 1, weight: .regular),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        )
        let size = time.size()
        time.draw(at: CGPoint(x: line.maxX - RowGeometry.footerInset - size.width, y: line.midY - size.height / 2))
    }

    /// Fainter than words, and stronger than the secondary label, which thins out on a symbol's strokes.
    /// Made on each use: a colour given an alpha keeps the appearance it was made in.
    private static var iconColor: NSColor { .labelColor.withAlphaComponent(0.65) }

    /// A symbol at its own proportions in the middle of `slot`.
    private func draw(
        symbol name: String,
        size       : CGFloat,
        weight     : NSFont.Weight,
        color      : NSColor,
        in slot    : CGRect
    ) {
        let key = SymbolImageKey(
            name      : name,
            size      : size,
            weight    : weight,
            color     : color,
            appearance: NSAppearance.currentDrawing().name
        )
        guard let symbol = Self.symbolImage(for: key) else { return }
        symbol.draw(in: CGRect(
            x     : slot.midX - symbol.size.width / 2,
            y     : slot.midY - symbol.size.height / 2,
            width : symbol.size.width,
            height: symbol.size.height
        ))
    }

    /// Made once for each look: a row draws its symbols again at every step of a scroll.
    static func symbolImage(for key: SymbolImageKey) -> NSImage? {
        if let made = symbolImages[key] { return made }

        let palette       = key.name.hasSuffix(".circle.fill") ? [.white, key.color] : [key.color]
        let configuration = NSImage.SymbolConfiguration(pointSize: key.size, weight: key.weight)
            .applying(NSImage.SymbolConfiguration(paletteColors: palette))
        let image = NSImage(systemSymbolName: key.name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        symbolImages[key] = image
        return image
    }

    private(set) static var symbolImages: [SymbolImageKey: NSImage] = [:]

    /// The icon of what the line is about: its step's, or that of the step that counts most.
    private static func symbolName(of steps: [ToolStep], ending: TranscriptItem.TurnEnding?) -> String {
        let shown = ending == nil ? steps.suffix(1) : steps[...]
        let first = [ToolStep.Kind.edit, .command, .search, .web, .read, .tool, .thought].first { kind in shown.contains { $0.kind == kind } }
        if first == .command, shown.allSatisfy({ $0.kind != .command || $0.isGit }) { return ToolStep.gitSymbolName }
        return ToolStep.symbolName(of: first ?? .tool)
    }

    // MARK: Running

    /// A wave of light over the words of the line the agent is at, on the render server.
    func showShimmers(_ row: PreparedRow) {
        guard row.item.isRunningTools || row.item.kind == .thinking,
              let block = row.text.blocks.first,
              let frame = row.geometry.blockTexts.first else {
            shimmerSummary?.stop()
            shimmerSummary?.isHidden = true
            return
        }
        let view = shimmerSummary ?? ShimmerTextView()
        if shimmerSummary == nil {
            shimmerSummary = view
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        // As wide as the words, so the wave spends no time past them.
        let words     = row.geometry.blocks[0].width - ToolLineMetrics.textInset - ToolLineMetrics.trailingInset
        view.frame    = CGRect(x: frame.minX, y: frame.minY, width: min(frame.width, words.rounded(.up) + 1), height: frame.height)
        view.isHidden = lineMorph != nil
        view.configure(text: block.attributed(style), color: TranscriptColors.accent(style.theme))
    }
}
#endif
