#if os(macOS)
import AppKit
import SwiftUI

extension TranscriptRowView {

    // MARK: Tool line

    /// A tool line, or the line of an answered request: no box, just its icon in the text's own margin, its words
    /// and what came of it. With the line open a thread runs down from the icon through the steps.
    func drawToolLine(_ row: PreparedRow, header: CGRect) {
        let around = NSBezierPath(cgPath: CoCoRadii.path(
            CGRect(
                x     : header.minX - ToolLineMetrics.outset,
                y     : header.minY,
                width : header.width - ToolLineMetrics.trailingInset + 3 * ToolLineMetrics.outset + ToolLineMetrics.mark,
                height: header.height
            ),
            radius: CoCoRadii.control
        ))
        if isHoveringLine {
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
            around.fill()
        }
        if isOutlined { strokeFocus(around) }
        drawThread(row, from: header)
        if lineMorph == nil { drawLineMarks(row, header: header) }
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
                draw(to: ToolLineMetrics.output(in: frame).maxY)
                top = ToolLineMetrics.output(in: frame).maxY
            }
        }
    }

    /// The line's icon, mark and time.
    func drawLineMarks(_ row: PreparedRow, header: CGRect) {
        let icon = ToolLineMetrics.icon(in: header)
        switch row.item.kind {
        case .toolRun(let steps, _, let ending, let duration):
            draw(
                symbol: Self.symbolName(of: steps, ending: ending),
                size  : 12.5,
                weight: .medium,
                color : ending == nil ? TranscriptColors.accent(style.theme) : Self.iconColor,
                in    : icon
            )
            if ending != nil {
                // Some steps failed and the agent went on: the words say how many, and no mark sums it up.
                let failures = steps.count { $0.state == .failed }
                let state: ToolStep.State? = failures == steps.count ? .failed : failures == 0 ? .completed : nil
                drawState(ending == .stopped ? nil : state, duration: duration, in: header, opens: true)
            }
        case .agentInteraction(let interaction):
            let color: NSColor = switch interaction.resolution {
            case .approved, .answered: .systemGreen
            case .denied:              .systemRed
            case .cancelled, nil:      .secondaryLabelColor
            }
            draw(symbol: interaction.compactSymbolName, size: 12.5, weight: .medium, color: color, in: icon)
        case .thinking:
            draw(
                symbol: ToolStep.symbolName(of: .thought),
                size  : 12.5,
                weight: .medium,
                color : TranscriptColors.accent(style.theme),
                in    : icon
            )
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
            color : step.state == .running ? TranscriptColors.accent(style.theme) : Self.iconColor,
            in    : ToolLineMetrics.icon(in: line)
        )
        // A moment is no news; the time is there for the steps that took some.
        drawState(
            step.state == .running || step.kind == .thought ? nil : step.state,
            duration: step.duration.flatMap { $0 >= 1 ? $0 : nil },
            in      : line,
            opens   : false
        )
    }

    /// The first line of a step: a thought takes several, and its icon stays by the first.
    private func stepLine(in frame: CGRect) -> CGRect {
        let font = style.textFont(ofSize: style.toolPointSize)
        let line = (font.ascender - font.descender + font.leading).rounded(.up) + 2 * ToolLineMetrics.stepVertical
        return CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: min(frame.height, line))
    }

    /// The time and the state mark, in the same columns in the header and in the steps.
    private func drawState(
        _ state : ToolStep.State?,
        duration: TimeInterval?,
        in line : CGRect,
        opens   : Bool
    ) {
        let slot = ToolLineMetrics.stateMark(in: line, opens: opens)
        switch state {
        case .completed:
            draw(symbol: "checkmark", size: 9, weight: .semibold, color: .secondaryLabelColor, in: slot)
        case .failed:
            draw(symbol: "exclamationmark.circle.fill", size: 11, weight: .medium, color: .systemRed, in: slot)
        case .running, nil:
            break
        }
        guard let duration else { return }
        let time = NSAttributedString(
            string    : TranscriptWording.duration(duration),
            attributes: [
                .font           : NSFont.monospacedDigitSystemFont(ofSize: style.toolPointSize - 1, weight: .regular),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        )
        let size = time.size()
        time.draw(at: CGPoint(x: state == .completed || state == .failed ? slot.maxX + ToolLineMetrics.columnGap - 1 : slot.minX, y: line.midY - size.height / 2))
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
        let configuration = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
            .applying(NSImage.SymbolConfiguration(paletteColors: name.hasSuffix(".circle.fill") ? [.white, color] : [color]))
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        symbol.draw(in: CGRect(
            x     : slot.midX - symbol.size.width / 2,
            y     : slot.midY - symbol.size.height / 2,
            width : symbol.size.width,
            height: symbol.size.height
        ))
    }

    /// The icon of what the line is about: its step's, or that of the step that counts most.
    private static func symbolName(of steps: [ToolStep], ending: TranscriptItem.TurnEnding?) -> String {
        let kinds = ending == nil ? steps.suffix(1).map(\.kind) : steps.map(\.kind)
        let first = [ToolStep.Kind.edit, .command, .search, .web, .read, .tool, .thought].first(where: kinds.contains)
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
