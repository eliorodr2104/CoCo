#if os(macOS)
import AppKit
import SwiftUI

extension TranscriptRowView {

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let row else { return }
        let geometry = row.geometry
        let drift: CGFloat = 0
        drawSurface(row, geometry: geometry)
        if let avatar, let frame = geometry.avatar { avatar.draw(in: frame) }
        if let header = geometry.header { drawName(row, in: header) }
        if let footer = geometry.footer { drawFooter(row, in: footer) }
        // A box goes under all its parts, whichever of them is asked for.
        for index in row.text.blocks.indices {
            guard case .toolHeader = row.text.blocks[index].kind, Self.box(at: index, of: row).intersects(dirtyRect) else { continue }

            drawOutcome(from: index, of: row)
        }
        NSGraphicsContext.saveGraphicsState()
        if let sweep = isMorphing ? blurMorph?.frame : planFoldView?.frame {
            // The sweep draws what was on screen when it began. The rest of the reply can scroll into view meanwhile.
            // So does a plan's step that opens, down to the row's end.
            let uncovered = NSBezierPath(rect: bounds.union(sweep))
            uncovered.appendRect(sweep)
            uncovered.windingRule = .evenOdd
            uncovered.addClip()
        }
        for index in row.text.blocks.indices
        where geometry.blocks.indices.contains(index) && geometry.blocks[index].offsetBy(dx: drift, dy: 0).intersects(dirtyRect) {
            drawBlock(at: index, of: row)
        }
        NSGraphicsContext.restoreGraphicsState()
        if let frame = geometry.badge, let badge = DeliveryBadge(row.item.kind) { draw(badge, in: frame) }
        if let liftedArea {
            // What was picked up is in the hand, and only faintly here.
            (NSColor(named: style.theme.groundColorName) ?? .textBackgroundColor).withAlphaComponent(0.6).setFill()
            NSBezierPath(cgPath: CoCoRadii.path(liftedArea, radius: ToolLineMetrics.boxRadius)).fill()
        }
    }

    func drawBlock(at index: Int, of row: PreparedRow) {
        let block = row.text.blocks[index]
        let frame = row.geometry.blocks[index]

        switch block.kind {
        case .code(let language, let file, true):
            drawCodeBox(
                language: language,
                file    : file,
                index   : index,
                in      : frame
            )
            if isHeld(index, of: row) { strokeHeld(frame, radius: CodeLanguageStyle.cornerRadius) }
        case .quote:
            drawQuoteBar(in: frame)
        case .rule:
            drawRule(in: frame)
        case .toolStep(let step):
            drawToolStep(step, of: row, in: frame)
        case .planHeader:
            drawPlanIcon(in: frame)
        case .planStep(let step, let isOpen):
            drawPlanStep(step, isOpen: isOpen, block: index, in: frame)
        case .toolCommand:
            drawBox(ToolLineMetrics.box(in: frame), isHeld: isHeld(index, of: row))
        default:
            break
        }
        if handoffSweep != nil { return }
        // The Metal sweep draws them while they change.
        if index == 0, lineMorph != nil { return }
        guard stacks[index] != nil else { return }
        if let graph = block.graph { drawGraph(graph, at: index) }
        drawInlineSurfaces(of: block, at: index)
        let isCode = block.isCompleteCode
        if isCode {
            NSGraphicsContext.saveGraphicsState()
            textWindow(of: index).clip()
        }
        // A code block in the person's bubble has its own light surface, so it selects as any text does.
        drawSelection(inBlock: index)
        drawWords(of: index)
        if isCode {
            NSGraphicsContext.restoreGraphicsState()
            drawCodeFades(of: index)
        }
        if case .openLink(_, index, let range)? = focusedAction {
            for frame in surfaces(of: range, in: index, height: 1.45, outset: 1) {
                strokeFocus(NSBezierPath(cgPath: CoCoRadii.path(frame, radius: CoCoRadii.mini)))
            }
        }
    }

    func drawWords(of index: Int) {
        guard let (_, manager, container) = stacks[index] else { return }

        let origin = textFrame(of: index).origin
        let glyphs = manager.glyphRange(for: container)
        manager.drawBackground(forGlyphRange: glyphs, at: origin)
        manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }

    /// A quoted passage: a bar beside its words.
    private func drawQuoteBar(in frame: CGRect) {
        NSColor.labelColor.withAlphaComponent(0.25).setFill()
        NSBezierPath(
            roundedRect: CGRect(x: frame.minX, y: frame.minY, width: 3, height: frame.height),
            xRadius    : 1.5,
            yRadius    : 1.5
        ).fill()
    }

    private func drawRule(in frame: CGRect) {
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        NSRect(x: frame.minX, y: frame.midY.rounded(.down), width: frame.width, height: 1).fill(using: .sourceOver)
    }

    private func drawSurface(_ row: PreparedRow, geometry: RowGeometry) {
        let surface = geometry.surface
        switch RowGeometry.shape(of: row.item.kind) {
        case .bubble:
            drawBubble(row, geometry: geometry)

        case .interactiveBubble:
            break

        case .document:
            drawDocument(row, geometry: geometry)

        case .card:
            // Borderless text on the agent column (matching assistant replies), with no card chrome.
            if isOutlined {
                strokeFocus(NSBezierPath(cgPath: BubblePath.outline(around: surface)))
            }

        case .line, .divider:
            // A quiet caption with no surface of its own; focus still outlines it.
            let frame = geometry.text.insetBy(dx: -6, dy: -2)
            if case .providerChanged(let handoff) = row.item.kind { drawHandoff(handoff, of: row) }
            drawModelChange()
            if row.item.kind == .thinking, let line = geometry.blocks.first {
                drawLineMarks(row, header: line)
            } else if let header = Self.lineFrame(of: row) {
                drawToolLine(row, header: header)
            } else if isOutlined {
                strokeFocus(NSBezierPath(roundedRect: frame, xRadius: 4, yRadius: 4))
            }
        }
    }

    /// The quotes, which are the top of the message's own bubble: one tone over it up to where the message
    /// starts, with a hairline under each and a bar in the colour of whoever wrote the quoted words. A bubble
    /// of nothing but quotes keeps its own tone, and a row without a bubble has only the bars.
    func drawQuotes(
        of row   : PreparedRow,
        in bubble: CGPath?
    ) {
        let quotes = row.geometry.quotes
        guard let first = quotes.first, let last = quotes.last,
              let context = NSGraphicsContext.current?.cgContext
        else { return }

        if let bubble {
            let surface = row.geometry.surface
            let isBare  = last.band.maxY >= surface.maxY
            context.saveGState()
            context.addPath(bubble)
            context.clip()
            if !isBare {
                TranscriptColors.quoteSurface.setFill()
                first.band.union(last.band).fill(using: .sourceOver)
            }
            TranscriptColors.quoteDivider.setFill()
            for quote in quotes where quote != last || !isBare {
                // Between two quotes it starts at their text, and before the message it goes all the way.
                let start = quote == last ? quote.band.minX : quote.text.minX
                NSRect(x: start, y: quote.band.maxY - 1, width: quote.band.maxX - start, height: 1)
                    .fill(using: .sourceOver)
            }
            context.restoreGState()
        }

        for (index, place) in quotes.enumerated()
        where row.item.quotes.indices.contains(index) && quoteStacks.indices.contains(index) {
            TranscriptColors.quoteBar(
                quotesPerson: row.item.quotes[index].isFromPerson,
                theme       : style.theme
            ).setFill()
            NSBezierPath(roundedRect: place.bar, xRadius: place.bar.width / 2, yRadius: place.bar.width / 2).fill()

            let stacks = quoteStacks[index]
            for case let ((_, manager, container)?, frame?) in [(stacks.text, place.text), (stacks.note, place.note)] {
                manager.drawGlyphs(
                    forGlyphRange: manager.glyphRange(for: container),
                    at           : frame.origin
                )
            }
            if focusedAction == .openQuote(index: index) {
                let band = CGPath(rect: place.band.insetBy(dx: 1, dy: 1), transform: nil)
                strokeFocus(NSBezierPath(cgPath: bubble.map { band.intersection($0) } ?? band))
            }
        }
    }

    /// Focus is an outline, so it reads without colour (§3.3).
    func strokeFocus(_ path: NSBezierPath) {
        NSColor.keyboardFocusIndicatorColor.setStroke()
        path.lineWidth = 2
        path.stroke()
    }

    /// The header's name: the row's author's, or a sent message's recipient's after its arrow.
    private func drawName(_ row: PreparedRow, in frame: CGRect) {
        guard let name = TranscriptWording.header(for: row.item, assistantName: assistantName).name
        else { return }
        NSAttributedString(
            string    : name,
            attributes: [.font: style.textFont(ofSize: style.captionPointSize, weight: .bold),
                         .foregroundColor: NSColor.labelColor]
        ).draw(at: frame.origin)
    }


    /// How the turn ended at the column's start, and the time at its end, past the badge when there is one.
    private func drawFooter(_ row: PreparedRow, in frame: CGRect) {
        let words = footerWords(of: row)
        if let status = words.status {
            // One line, which ends in an ellipsis in a column too narrow for it.
            let height = status.size().height
            status.draw(
                with   : CGRect(x: frame.minX, y: frame.midY - height / 2, width: frame.width, height: height),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
            )
        }
        if let time = words.time {
            let size  = time.size()
            let badge = row.geometry.badge.map { $0.width + 4 } ?? 0
            time.draw(at: CGPoint(x: frame.maxX - RowGeometry.footerInset - badge - size.width, y: frame.midY - size.height / 2))
        }
    }

    /// The badge's symbol, quiet: its shape carries the meaning.
    private func draw(_ badge: DeliveryBadge, in frame: CGRect) {
        let colors: [NSColor] = [.secondaryLabelColor]
        let configuration = NSImage.SymbolConfiguration(pointSize: frame.height, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: colors))
        guard let symbol = NSImage(systemSymbolName: badge.symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        else { return }
        symbol.draw(in: frame)
    }

    /// The part of the row's selection inside `block`, in the system's colour.
    private func drawSelection(inBlock block: Int) {
        guard let (storage, manager, _) = stacks[block] else { return }
        // The stack outlives a selection change when its block is unchanged, so an old inversion is cleared first.
        manager.removeTemporaryAttribute(.foregroundColor,
                                         forCharacterRange: NSRange(location: 0, length: storage.length))
        guard let selection else { return }
        NSColor.selectedTextBackgroundColor.setFill()
        selectionRects(of: selection, inBlock: block).forEach { $0.fill() }
    }
}
#endif
