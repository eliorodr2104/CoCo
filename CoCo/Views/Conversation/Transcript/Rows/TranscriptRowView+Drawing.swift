#if os(macOS)
import AppKit
import SwiftUI

extension TranscriptRowView {

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let row else { return }
        let geometry = row.geometry
        let isPerson: Bool
        if case .personMessage = row.item.kind { isPerson = true } else { isPerson = false }

        let drift: CGFloat = 0
        drawSurface(row, geometry: geometry)
        if let avatar, let frame = geometry.avatar { avatar.draw(in: frame) }
        if let header = geometry.header { drawName(row, in: header) }
        if let footer = geometry.footer { drawTime(row, in: footer, isPerson: isPerson) }
        for index in row.text.blocks.indices
        where geometry.blocks.indices.contains(index) && geometry.blocks[index].offsetBy(dx: drift, dy: 0).intersects(dirtyRect) {
            drawBlock(at: index, of: row)
        }
        if let frame = geometry.badge, let badge = DeliveryBadge(row.item.kind) { draw(badge, in: frame) }
    }

    private func drawBlock(at index: Int, of row: PreparedRow) {
        if isMorphing, RowGeometry.shape(of: row.item.kind) == .document {
            return
        }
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
        case .quote:
            drawQuoteBar(in: frame)
        case .rule:
            drawRule(in: frame)
        case .toolStep(let step):
            drawToolStep(step, of: row, in: frame)
        case .toolOutput where focusedAction == .copyBlock(index: index):
            let copy = RowGeometry.copyControl(in: frame, kind: block.kind)
            strokeFocus(NSBezierPath(cgPath: CoCoRadii.path(copy, radius: CoCoRadii.mini)))
        default:
            break
        }
        // The Metal sweep draws them while they change.
        if index == 0, lineMorph != nil { return }
        guard stacks[index] != nil else { return }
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
            drawInterruptedRules(row, geometry: geometry)
            if row.item.kind == .thinking, let line = geometry.blocks.first {
                drawLineMarks(row, header: line)
            } else if let header = Self.lineFrame(of: row) {
                drawToolLine(row, header: header)
            } else if isOutlined {
                strokeFocus(NSBezierPath(roundedRect: frame, xRadius: 4, yRadius: 4))
            }
        }
    }

    /// A hairline on each side of the human control rows' content and of a stopped turn's line, from the column's
    /// edge to a gap short of it.
    private func drawInterruptedRules(_ row: PreparedRow, geometry: RowGeometry) {
        guard case .executionInterrupted = row.item.kind else { return }
        let gap: CGFloat = 12
        let y = geometry.text.midY.rounded(.down)
        NSColor.separatorColor.setFill()
        for (start, end) in [(geometry.surface.minX, geometry.text.minX - gap),
                             (geometry.text.maxX + gap, geometry.surface.maxX)]
        where end > start {
            NSRect(x: start, y: y, width: end - start, height: 1).fill()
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


    /// The time sits at the bubble's inner corner, in from its edge, past the
    /// badge when there is one: bottom left under the person's, bottom right under the worker's.
    private func drawTime(_ row: PreparedRow, in frame: CGRect, isPerson: Bool) {
        guard row.item.endsGroup, style.showsTimes else { return }
        let key = FooterTimeKey(
            item     : row.item.id,
            date     : row.item.date,
            pointSize: style.captionPointSize - 1
        )
        if footerTime?.key != key {
            // The colour is the dynamic tertiary label, so a kept string still follows the appearance.
            let text = NSAttributedString(
                string    : TranscriptWording.header(for: row.item, assistantName: assistantName).time,
                attributes: [.font: style.textFont(ofSize: key.pointSize),
                             .foregroundColor: NSColor.tertiaryLabelColor]
            )
            footerTime = (key, text, text.size())
        }
        guard let (_, time, size) = footerTime else { return }
        let badge = row.geometry.badge.map { $0.width + 4 } ?? 0
        let x     = isPerson ? frame.minX + RowGeometry.footerInset + badge
                             : frame.maxX - RowGeometry.footerInset - badge - size.width
        time.draw(at: CGPoint(x: x, y: frame.midY - size.height / 2))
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
