#if os(macOS)
import AppKit
import SwiftUI

extension TranscriptRowView {

    // MARK: Tool line

    /// The card of a tool line, or the closed card of an answered request: the header with its icon,
    /// time and state, and with the line open a hairline between it and the steps.
    func drawToolCard(_ row: PreparedRow, header: CGRect) {
        var card = header
        if case .toolRun = row.item.kind { card = row.geometry.surface }
        let path = Self.roundedPath(card, radius: ToolCardMetrics.cornerRadius)

        TranscriptColors.codeSurface(style.theme).setFill()
        path.fill()
        if isHoveringLine {
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            NSColor.labelColor.withAlphaComponent(0.045).setFill()
            header.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        if card.height > header.height {
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
            NSRect(x: card.minX + 1, y: header.maxY, width: card.width - 2, height: 1).fill()
        }
        NSColor.labelColor.withAlphaComponent(0.10).setStroke()
        path.lineWidth = 1
        path.stroke()
        if isOutlined { strokeFocus(path) }

        let icon = ToolCardMetrics.icon(in: header)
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
                drawState(ending == .stopped ? nil : state, duration: duration, in: header)
            }
        case .agentInteraction(let interaction):
            let color: NSColor = switch interaction.resolution {
            case .approved, .answered: .systemGreen
            case .denied:              .systemRed
            case .cancelled, nil:      .secondaryLabelColor
            }
            draw(symbol: interaction.compactSymbolName, size: 12.5, weight: .medium, color: color, in: icon)
        default:
            break
        }
    }

    func drawToolStep(_ index: Int, of row: PreparedRow, in frame: CGRect) {
        guard case .toolRun(let steps, _, _, _) = row.item.kind, steps.indices.contains(index) else { return }
        let step = steps[index]
        draw(
            symbol: step.symbolName,
            size  : 11,
            weight: .regular,
            color : step.state == .running ? TranscriptColors.accent(style.theme) : Self.iconColor,
            in    : ToolCardMetrics.icon(in: frame)
        )
        // A moment is no news; the time is there for the steps that took some.
        drawState(
            step.state == .running || step.kind == .thought ? nil : step.state,
            duration: step.duration.flatMap { $0 >= 1 ? $0 : nil },
            in      : frame
        )
    }

    /// The recessed box of a command and its output, on the ground the card lies on.
    func drawToolBox(in frame: CGRect) {
        let path = Self.roundedPath(ToolCardMetrics.box(in: frame), radius: ToolCardMetrics.boxRadius)
        (NSColor(named: style.theme.groundColorName) ?? .textBackgroundColor).setFill()
        path.fill()
        NSColor.labelColor.withAlphaComponent(0.07).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    /// The time and the state mark, in the same columns in the header and in the steps.
    private func drawState(
        _ state : ToolStep.State?,
        duration: TimeInterval?,
        in line : CGRect
    ) {
        let slot = ToolCardMetrics.stateMark(in: line)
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
                .foregroundColor: NSColor.tertiaryLabelColor,
            ]
        )
        let size = time.size()
        time.draw(at: CGPoint(x: slot.minX - ToolCardMetrics.columnGap + 2 - size.width, y: line.midY - size.height / 2))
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

    /// Half a point in, so the one-point hairline stays inside `frame`.
    private static func roundedPath(_ frame: CGRect, radius: CGFloat) -> NSBezierPath {
        NSBezierPath(
            cgPath: CoCoRadii.shape(radius - 0.5)
                .path(in: frame.insetBy(dx: 0.5, dy: 0.5))
                .cgPath
        )
    }

    // MARK: Running

    /// The spinner in the state's place while the line's turn is going.
    func showSpinner(_ row: PreparedRow) {
        guard row.item.isRunningTools, let header = Self.lineFrame(of: row) else {
            spinner?.stopAnimation(nil)
            return
        }
        let indicator = spinner ?? makeSpinner()
        spinner = indicator
        indicator.frame = ToolCardMetrics.stateMark(in: header).insetBy(dx: -2, dy: -2)
        indicator.startAnimation(nil)
    }

    private func makeSpinner() -> NSProgressIndicator {
        let indicator = NSProgressIndicator()
        indicator.style                = .spinning
        indicator.controlSize          = .small
        indicator.isDisplayedWhenStopped = false
        indicator.setAccessibilityElement(false)
        addSubview(indicator)
        return indicator
    }

    /// A wave of light over the words of a running line, on the render server.
    func showShimmers(_ row: PreparedRow) {
        guard row.item.isRunningTools,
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
        view.frame    = frame
        view.isHidden = false
        view.configure(text: block.attributed(style), color: TranscriptColors.accent(style.theme))
    }
}
#endif
