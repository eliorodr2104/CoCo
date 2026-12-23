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
        drawSurface(row, geometry: geometry, isPerson: isPerson)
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
        let text  = row.geometry.blockTexts[index]

        switch block.kind {
        case .code(let language, true):
            drawCodeBox(
                language: language,
                in      : frame,
                textRect: text,
                index   : index
            )
        case .quote:
            NSColor.tertiaryLabelColor.setFill()
            NSRect(x: frame.minX, y: frame.minY, width: 3, height: frame.height).fill()
        case .rule:
            NSColor.separatorColor.setFill()
            NSRect(x: frame.minX, y: frame.midY.rounded(), width: frame.width, height: 1).fill()
        case .toolStep(let step):
            drawToolStep(step, of: row, in: frame)
        case .toolOutput:
            drawToolBox(in: frame)
        default:
            break
        }
        guard let (_, manager, container) = stacks[index] else { return }
        // A code block in the person's bubble has its own light surface, so it selects as any text does.
        drawSelection(inBlock: index)
        let glyphs = manager.glyphRange(for: container)
        manager.drawBackground(forGlyphRange: glyphs, at: text.origin)
        manager.drawGlyphs(forGlyphRange: unveiledGlyphs(of: index, in: glyphs), at: text.origin)
        if case .openLink(_, index, let range)? = focusedAction {
            strokeFocus(around: range, in: index, origin: text.origin)
        }
    }

    private func drawSurface(_ row: PreparedRow, geometry: RowGeometry, isPerson: Bool) {
        let surface = geometry.surface
        switch RowGeometry.shape(of: row.item.kind) {
        case .bubble:
            drawBubble(row, geometry: geometry, isPerson: isPerson)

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
            if let header = Self.lineFrame(of: row) {
                drawToolCard(row, header: header)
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

    func strokeFocus(around range: NSRange, in block: Int, origin: CGPoint) {
        guard let (_, manager, container) = stacks[block] else { return }
        let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        manager.enumerateEnclosingRects(
            forGlyphRange           : glyphs,
            withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
            in                      : container
        ) { rect, _ in
            let frame = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -2, dy: -1)
            self.strokeFocus(NSBezierPath(roundedRect: frame, xRadius: 3, yRadius: 3))
        }
    }

    /// Draws the shared Xcode-style code box chrome (surface, border, language icon/name, header
    /// divider, line-number gutter) matching `CodeBoxView`, with no Run button for agent code blocks.
    private func drawCodeBox(
        language: String?,
        in frame: CGRect,
        textRect: CGRect,
        index   : Int
    ) {
        // Half a point in, so the one-point hairline stays inside the box as `strokeBorder` does.
        let path = NSBezierPath(
            cgPath: CoCoRadii.shape(CodeLanguageStyle.cornerRadius - 0.5)
                .path(in: frame.insetBy(dx: 0.5, dy: 0.5))
                .cgPath
        )
        TranscriptColors.codeSurface(style.theme).setFill()
        path.fill()

        let bodyTop = (frame.minY + CodeLanguageStyle.headerHeight).rounded()
        let gutterWidth = CodeLanguageStyle.gutterWidth
        let dividerColor = NSColor.labelColor.withAlphaComponent(0.06)

        // Subtle gutter background & vertical separator
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        let gutterTint = NSColor.labelColor.withAlphaComponent(0.025)
        gutterTint.setFill()
        NSRect(
            x     : frame.minX,
            y     : bodyTop,
            width : gutterWidth,
            height: max(0, frame.maxY - bodyTop)
        ).fill()
        NSGraphicsContext.restoreGraphicsState()

        dividerColor.setFill()
        NSRect(
            x     : frame.minX + gutterWidth,
            y     : bodyTop + 1,
            width : 1,
            height: max(0, frame.maxY - bodyTop - 2)
        ).fill()

        NSColor.labelColor.withAlphaComponent(0.10).setStroke()
        path.lineWidth = 1
        path.stroke()

        // Header divider
        dividerColor.setFill()
        NSRect(x: frame.minX + 1, y: bodyTop, width: max(0, frame.width - 2), height: 1).fill()

        // Leading language SF icon + name
        let spec = CodeLanguageStyle.spec(for: language)
        var textX = frame.minX + 11
        let headerMidY = frame.minY + CodeLanguageStyle.headerHeight / 2
        if let icon = CodeLanguageStyle.image(for: language, pointSize: 10.5) {
            let iconSide: CGFloat = 13
            icon.draw(in: CGRect(
                x     : textX,
                y     : (headerMidY - iconSide / 2).rounded(),
                width : iconSide,
                height: iconSide
            ))
            textX += iconSide + 6
        }
        let label = NSAttributedString(
            string    : spec.displayName,
            attributes: [
                .font           : NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        )
        let labelSize = label.size()
        label.draw(at: CGPoint(x: textX, y: (headerMidY - labelSize.height / 2).rounded()))

        drawLineNumbers(
            in      : frame,
            textRect: textRect,
            block   : index,
            gutter  : gutterWidth
        )
        drawCopyControl(in: frame, isFocused: focusedAction == .copyBlock(index: index))
    }

    private func drawLineNumbers(
        in frame: CGRect,
        textRect: CGRect,
        block   : Int,
        gutter  : CGFloat
    ) {
        guard stacks.indices.contains(block),
              let (storage, manager, _) = stacks[block] else { return }

        let source = storage.string as NSString
        let font     = CodeLanguageStyle.gutterFont(style.codeFont())
        // The code's own baseline within a line, so the smaller numbers sit on it whatever the spacing.
        let baseline = manager.defaultBaselineOffset(for: style.codeFont())
        let attributes: [NSAttributedString.Key: Any] = [
            .font           : font,
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]

        var start = 0
        var lineNumber = 1
        while start < source.length {
            let paragraphRange = source.paragraphRange(for: NSRange(location: start, length: 0))
            let glyphIndex = manager.glyphIndexForCharacter(at: paragraphRange.location)
            let lineRect = manager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            let number = NSAttributedString(string: "\(lineNumber)", attributes: attributes)
            let drawPoint = CGPoint(
                x: frame.minX + gutter - 7 - number.size().width,
                y: textRect.minY + lineRect.minY + baseline - font.ascender
            )
            number.draw(at: drawPoint)
            start = NSMaxRange(paragraphRange)
            lineNumber += 1
        }
        // Trailing empty line if source ends with newline or is empty.
        if source.length == 0 || source.character(at: source.length - 1) == 0x0A {
            let number = NSAttributedString(string: "\(lineNumber)", attributes: attributes)
            let top = source.length == 0 ? 0 : manager.extraLineFragmentRect.minY
            number.draw(at: CGPoint(
                x: frame.minX + gutter - 7 - number.size().width,
                y: textRect.minY + top + baseline - font.ascender
            ))
        }
    }

    /// The icon is a subview; the keyboard's focus on it is outlined here.
    private func drawCopyControl(in block: CGRect, isFocused: Bool) {
        guard isFocused else { return }
        let frame = RowGeometry.copyControl(in: block, style: style)
        strokeFocus(NSBezierPath(roundedRect: frame.insetBy(dx: -3, dy: -1), xRadius: 4, yRadius: 4))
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
