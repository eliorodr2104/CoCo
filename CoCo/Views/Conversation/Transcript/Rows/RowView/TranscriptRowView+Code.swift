#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Long lines

    /// Where a block's text is drawn: a code block's moves left as its long lines are read.
    func textFrame(of block: Int) -> CGRect {
        guard let row, row.geometry.blockTexts.indices.contains(block) else { return .zero }

        return row.geometry.blockTexts[block].offsetBy(dx: -(codeOffsets[block] ?? 0), dy: 0)
    }

    /// Where a block's text can be seen: a code block's stays right of its line numbers.
    func textWindow(of block: Int) -> CGRect {
        guard let row, row.geometry.blocks.indices.contains(block) else { return .zero }

        let frame = row.geometry.blocks[block]
        guard row.text.blocks[block].isCompleteCode else { return frame }

        let gutter = CodeLanguageStyle.gutterWidth + 1
        return CGRect(x: frame.minX + gutter, y: frame.minY, width: frame.width - gutter - 1, height: frame.height)
    }

    /// How far a code block's text can move left until its longest line ends in the box.
    private func codeTravel(of block: Int) -> CGFloat {
        guard let row, row.text.blocks.indices.contains(block), row.text.blocks[block].isCompleteCode else { return 0 }

        let room = textWindow(of: block).width - 2 * CodeLanguageStyle.codeHorizontalPadding
        return max(0, row.geometry.blockTexts[block].width - 1 - room)
    }

    /// A swipe that starts sideways over code with long lines moves the code; any other scrolls the chat.
    override func scrollWheel(with event: NSEvent) {
        // A wheel has no phases: each of its steps decides anew.
        if event.phase == .began || event.phase == .mayBegin || event.phase == [] && event.momentumPhase == [] {
            swipe = nil
        }
        if swipe == nil, let row, event.scrollingDeltaX != 0 || event.scrollingDeltaY != 0 {
            let point = convert(event.locationInWindow, from: nil)
            let code  = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                ? row.geometry.blocks.indices.first { row.geometry.blocks[$0].contains(point) && codeTravel(of: $0) > 0 }
                : nil
            swipe = code.map { .code(block: $0) } ?? .chat
        }
        guard case .code(let block)? = swipe, let row, row.geometry.blocks.indices.contains(block) else {
            super.scrollWheel(with: event)
            return
        }
        let step   = event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.scrollingDeltaX * 12
        let before = codeOffsets[block] ?? 0
        let after  = min(max(0, before - step), codeTravel(of: block))
        guard after != before else { return }

        codeOffsets[block] = after
        placedLinks        = nil
        setNeedsDisplay(row.geometry.blocks[block])
    }

    // MARK: Code box

    /// The box of a finished code block: the language or the file it is from, and the line numbers. Its Copy
    /// button is a subview.
    func drawCodeBox(
        language: String?,
        file    : String?,
        index   : Int,
        in frame: CGRect
    ) {
        TranscriptColors.codeSurface(style.theme).setFill()
        NSBezierPath(cgPath: CoCoRadii.path(frame, radius: CodeLanguageStyle.cornerRadius)).fill()
        drawCodeHeader(language: language, file: file, in: frame)
        drawLineNumbers(of: index, in: frame)
        if focusedAction == .copyBlock(index: index), let row {
            let copy = RowGeometry.copyControl(in: frame, kind: row.text.blocks[index].kind).insetBy(dx: -2, dy: -2)
            strokeFocus(NSBezierPath(cgPath: CoCoRadii.path(copy, radius: copy.height / 2)))
        }
    }

    private func drawCodeHeader(
        language: String?,
        file    : String?,
        in frame: CGRect
    ) {
        let middle = frame.minY + CodeLanguageStyle.headerHeight / 2
        let slot   = CGRect(x: frame.minX + 11, y: middle - 7, width: 14, height: 14)
        if let icon = CodeLanguageStyle.image(for: language, pointSize: 10.5) {
            icon.draw(in: CGRect(
                x     : slot.midX - icon.size.width / 2,
                y     : slot.midY - icon.size.height / 2,
                width : icon.size.width,
                height: icon.size.height
            ))
        }
        let language = CodeLanguageStyle.spec(for: language).displayName
        let label    = NSMutableAttributedString(
            string    : file.map { ($0 as NSString).lastPathComponent } ?? language,
            attributes: [
                .font           : NSFont.systemFont(ofSize: 11, weight: file == nil ? .medium : .semibold),
                .foregroundColor: file == nil ? NSColor.secondaryLabelColor : .labelColor,
            ]
        )
        if file != nil {
            label.append(NSAttributedString(
                string    : "  \(language)",
                attributes: [
                    .font           : NSFont.systemFont(ofSize: 11),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ]
            ))
        }
        let left = slot.maxX + 6
        let size = label.size()
        label.draw(
            with   : CGRect(
                x     : left,
                y     : (middle - size.height / 2).rounded(),
                width : frame.maxX - 11 - CodeLanguageStyle.copyPillSize.width - 8 - left,
                height: size.height
            ),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        )
    }

    private func drawLineNumbers(
        of block: Int,
        in frame: CGRect
    ) {
        guard stacks.indices.contains(block), let (storage, manager, _) = stacks[block] else { return }

        let source = storage.string as NSString
        let font   = CodeLanguageStyle.gutterFont(style.codeFont())
        let top    = textFrame(of: block).minY
        // The code's own baseline within a line, so the smaller numbers sit on it whatever the spacing.
        let baseline = manager.defaultBaselineOffset(for: style.codeFont())
        let attributes: [NSAttributedString.Key: Any] = [
            .font           : font,
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]
        func draw(_ line: Int, at y: CGFloat) {
            let number = NSAttributedString(string: "\(line)", attributes: attributes)
            number.draw(at: CGPoint(
                x: frame.minX + CodeLanguageStyle.gutterWidth - 7 - number.size().width,
                y: top + y + baseline - font.ascender
            ))
        }

        var start = 0
        var line  = 1
        while start < source.length {
            let paragraph = source.paragraphRange(for: NSRange(location: start, length: 0))
            draw(line, at: manager.lineFragmentRect(forGlyphAt: manager.glyphIndexForCharacter(at: paragraph.location), effectiveRange: nil).minY)
            start = NSMaxRange(paragraph)
            line += 1
        }
        // The empty line after a last line break.
        if source.length == 0 || source.character(at: source.length - 1) == 0x0A {
            draw(line, at: source.length == 0 ? 0 : manager.extraLineFragmentRect.minY)
        }
    }

    /// Fades the code out at an edge it goes on past.
    func drawCodeFades(of block: Int) {
        let travel = codeTravel(of: block)
        guard travel > 0, let context = NSGraphicsContext.current?.cgContext else { return }

        let offset = codeOffsets[block] ?? 0
        let window = textWindow(of: block)
        let ground = TranscriptColors.codeSurface(style.theme)
        let body   = CGRect(
            x     : window.minX,
            y     : window.minY + CodeLanguageStyle.headerHeight + 1,
            width : window.width,
            height: window.height - CodeLanguageStyle.headerHeight - 2
        )
        guard let fade = CGGradient(
            colorsSpace: nil,
            colors     : [ground.withAlphaComponent(0).cgColor, ground.cgColor] as CFArray,
            locations  : [0, 1]
        ) else { return }

        context.saveGState()
        context.addPath(CoCoRadii.path(
            (row?.geometry.blocks[block] ?? .zero).insetBy(dx: 1, dy: 1),
            radius: CodeLanguageStyle.cornerRadius - 1
        ))
        context.clip()
        context.clip(to: body)
        let reach: CGFloat = 28
        // They come in with the first points of travel, so nothing pops at the ends.
        context.setAlpha(min(1, offset / reach))
        context.drawLinearGradient(fade, start: CGPoint(x: body.minX + reach, y: 0), end: CGPoint(x: body.minX, y: 0), options: [])
        context.setAlpha(min(1, (travel - offset) / reach))
        context.drawLinearGradient(fade, start: CGPoint(x: body.maxX - reach, y: 0), end: CGPoint(x: body.maxX, y: 0), options: [])
        context.restoreGState()
    }
}
#endif
