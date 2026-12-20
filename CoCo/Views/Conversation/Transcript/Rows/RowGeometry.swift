#if os(macOS)
import AppKit

/// Computes the flipped-coordinate geometry of every part of a transcript row.
/// Shared between off-main-thread measurement and on-main-thread drawing.
nonisolated struct RowGeometry: Sendable, Hashable {

    static let gutter: CGFloat = 16
    static let avatarSide: CGFloat = 28
    static let cardPadding = CGSize(width: 12, height: 8)
    static let blockSpacing: CGFloat = 8
    static let ruleHeight: CGFloat = 9

    let rowWidth: CGFloat
    let height: CGFloat
    let header: CGRect?
    let footer: CGRect?
    let avatar: CGRect?
    let surface: CGRect
    let interactionCard: CGRect?
    let errorSuggestions: CGRect?
    let text: CGRect
    let blocks: [CGRect]
    let blockTexts: [CGRect]
    let badge: CGRect?
    let quote: CGRect?
    let quoteName: CGRect?
    let quoteText: CGRect?

    struct QuoteSize: Sendable, Hashable {
        let text: CGSize
        let width: CGFloat
        let name: CGFloat?
    }

    static let quoteInset: CGFloat = 6
    static let quoteBar: CGFloat = 2
    static let quotePadding = NSEdgeInsets(top: 5, left: 11, bottom: 5, right: 8)
    static let quoteLines = 2
    static let footerInset: CGFloat = 8
    static let footerActionHeight: CGFloat = 20
    static let footerActionSpacing: CGFloat = 2

    static let columnMaxWidth: CGFloat = ConversationLayout.columnWidth
    static let columnMargin: CGFloat = 24
    static let bubbleShare: CGFloat = 0.78
    static let bubblePadding = CGSize(width: 16, height: 11)
    static let documentPadding = CGSize(width: 0, height: 2)
    static let interactionCardGap: CGFloat = 8
    static let dividerRoom: CGFloat = 6

    static func column(rowWidth: CGFloat) -> (start: CGFloat, width: CGFloat) {
        let width = max(0, min(columnMaxWidth, rowWidth - 2 * columnMargin)).rounded(.down)
        return (((rowWidth - width) / 2).rounded(), width)
    }

    static func textWidthLimit(
        for kind: TranscriptItem.Kind,
        rowWidth: CGFloat,
        style: TranscriptStyle
    ) -> CGFloat {
        max(
            40,
            surfaceLimit(for: kind, rowWidth: rowWidth, isWide: false) - 2 * padding(of: kind, style)
        )
    }

    private static func padding(
        of kind: TranscriptItem.Kind,
        _ style: TranscriptStyle
    ) -> CGFloat {
        switch shape(of: kind) {
        case .bubble: bubblePadding.width
        case .document, .line, .interactiveBubble, .card: 0
        case .divider: cardPadding.width
        }
    }

    static func thinkingSize(_ style: TranscriptStyle) -> CGSize {
        let side = (style.bodyPointSize * 1.2).rounded(.up)
        return CGSize(width: (side * 30 / 17).rounded(), height: side)
    }

    static func textWidthLimit(
        for block: PreparedBlock.Kind,
        in kind: TranscriptItem.Kind,
        rowWidth: CGFloat,
        style: TranscriptStyle
    ) -> CGFloat {
        let column: CGFloat
        if isWide(block) {
            column = surfaceLimit(for: kind, rowWidth: rowWidth, isWide: true) - 2 * padding(of: kind, style)
        } else {
            column = textWidthLimit(for: kind, rowWidth: rowWidth, style: style)
        }
        let insets = blockInsets(block, style: style)
        return max(40, column - insets.left - insets.right).rounded(.down)
    }

    static func quoteWidthLimit(
        for kind: TranscriptItem.Kind,
        rowWidth: CGFloat,
        style: TranscriptStyle
    ) -> CGFloat {
        let block = surfaceLimit(for: kind, rowWidth: rowWidth, isWide: false) - 2 * quoteInset
        return max(40, block - quotePadding.left - quotePadding.right).rounded(.down)
    }

    static func copyControl(in block: CGRect, style: TranscriptStyle) -> CGRect {
        let size = CodeLanguageStyle.copyPillSize
        let y = block.minY + ((CodeLanguageStyle.headerHeight - size.height) / 2).rounded()
        return CGRect(
            x     : block.maxX - 11 - size.width,
            y     : y,
            width : size.width,
            height: size.height
        )
    }

    init(
        item: TranscriptItem,
        rowWidth: CGFloat,
        style: TranscriptStyle,
        blocks: [PreparedBlock.Kind],
        sizes: [CGSize],
        quote: QuoteSize? = nil,
        interactionSize: CGSize? = nil,
        errorSuggestionSize: CGSize? = nil
    ) {
        self.rowWidth = rowWidth
        let insets = blocks.map { Self.blockInsets($0, style: style) }

        var local: [CGRect] = []
        var stackWidth: CGFloat = 0
        var stackHeight: CGFloat = 0
        for (index, (kind, size)) in zip(blocks, sizes).enumerated() {
            if index > 0 {
                let extraGap: CGFloat
                if case .executionFailed = item.kind, index == 1 {
                    extraGap = 4
                } else {
                    extraGap = 0
                }
                stackHeight += Self.spacing(after: blocks[index - 1], before: kind) + extraGap
            }
            let inset = insets[index]
            let height = kind == .rule ? Self.ruleHeight : size.height + inset.top + inset.bottom
            let frame = CGRect(
                x: 0,
                y: stackHeight,
                width: size.width + inset.left + inset.right,
                height: height
            )
            local.append(frame)
            stackWidth = max(stackWidth, frame.width)
            stackHeight = frame.maxY
        }

        let textSize = item.kind == .thinking
            ? Self.thinkingSize(style)
            : CGSize(width: stackWidth, height: stackHeight)
        let isWide = blocks.contains(where: Self.isWide)
        let caption = style.captionLineHeight
        let limit = Self.surfaceLimit(for: item.kind, rowWidth: rowWidth, isWide: isWide)
        let isPerson: Bool
        if case .personMessage = item.kind { isPerson = true } else { isPerson = false }

        var placedQuote: (block: CGRect, name: CGRect?, text: CGRect)?
        var placedInteractionCard: CGRect?
        var placedErrorSuggestions: CGRect?

        switch Self.shape(of: item.kind) {
        case .bubble:
            let hasHeader = !item.continuesGroup
            let hasName = hasHeader && !isPerson && style.showsAuthors
            let top = hasName ? caption + 2 : 0
            let long = Self.isLong(item.kind) && !isWide
            let inside = Self.bubblePadding
            let column = Self.column(rowWidth: rowWidth)
            let padding = Self.quotePadding
            let measured = quote.map { quote in
                (
                    width: max(quote.text.width, quote.name ?? 0) + padding.left + padding.right,
                    height: padding.top + (quote.name == nil ? 0 : caption + 1) + quote.text.height + padding.bottom
                )
            }
            let room = measured.map { $0.height + 2 * Self.quoteInset - inside.height } ?? 0
            let content = max(
                textSize.width + 2 * inside.width,
                (measured?.width ?? 0) + 2 * Self.quoteInset
            )
            let width = long ? limit : min(limit, content)
            let bubbleX = isPerson ? column.start + column.width - width : column.start
            let surface = CGRect(
                x: bubbleX,
                y: top,
                width: width,
                height: textSize.height + 2 * inside.height + room
            )
            let hasBadge = DeliveryBadge(item.kind) != nil

            self.surface = surface
            self.text = CGRect(
                x: surface.minX + inside.width,
                y: surface.minY + inside.height + room,
                width: surface.width - 2 * inside.width,
                height: textSize.height
            )
            if let quote, let measured {
                let block = CGRect(
                    x: surface.minX + Self.quoteInset,
                    y: surface.minY + Self.quoteInset,
                    width: surface.width - 2 * Self.quoteInset,
                    height: measured.height
                )
                let name = quote.name.map { _ in
                    CGRect(
                        x: block.minX + padding.left,
                        y: block.minY + padding.top,
                        width: max(0, block.width - padding.left - padding.right),
                        height: caption
                    )
                }
                let text = CGRect(
                    x: block.minX + padding.left,
                    y: name.map { $0.maxY + 1 } ?? block.minY + padding.top,
                    width: quote.width,
                    height: quote.text.height
                )
                placedQuote = (block, name, text)
            }
            self.header = hasName
                ? CGRect(x: bubbleX, y: 0, width: width, height: caption)
                : nil
            let footer = (style.showsTimes && item.endsGroup && item.kind != .thinking) || hasBadge
                ? CGRect(x: bubbleX, y: surface.maxY + 2, width: width, height: caption)
                : nil
            self.footer = footer
            self.avatar = hasName
                ? CGRect(x: Self.gutter, y: top, width: Self.avatarSide, height: Self.avatarSide)
                : nil
            self.badge = footer.flatMap { line in
                guard hasBadge else { return nil }
                let side = (caption * 0.85).rounded()
                let x = isPerson ? line.minX + Self.footerInset : line.maxX - Self.footerInset - side
                return CGRect(x: x, y: line.midY - side / 2, width: side, height: side)
            }
            self.height = max(footer?.maxY ?? surface.maxY, self.avatar?.maxY ?? 0).rounded(.up)

        case .document:
            let hasHeader = !item.continuesGroup
            let hasName = hasHeader && style.showsAuthors
            let top = hasName ? caption + 2 : 0
            let inside = Self.documentPadding
            let column = Self.column(rowWidth: rowWidth)
            let padding = Self.quotePadding
            let measured = quote.map { quote in
                (
                    width: max(quote.text.width, quote.name ?? 0) + padding.left + padding.right,
                    height: padding.top + (quote.name == nil ? 0 : caption + 1) + quote.text.height + padding.bottom
                )
            }
            let room = measured.map { $0.height + 2 * Self.quoteInset - inside.height } ?? 0
            let surface = CGRect(
                x: column.start,
                y: top,
                width: limit,
                height: textSize.height + 2 * inside.height + room
            )
            let hasBadge = DeliveryBadge(item.kind) != nil

            self.surface = surface
            self.text = CGRect(
                x: surface.minX,
                y: surface.minY + inside.height + room,
                width: surface.width,
                height: textSize.height
            )
            if let quote, let measured {
                let block = CGRect(
                    x: surface.minX,
                    y: surface.minY + Self.quoteInset,
                    width: min(surface.width, measured.width),
                    height: measured.height
                )
                let name = quote.name.map { _ in
                    CGRect(
                        x: block.minX + padding.left,
                        y: block.minY + padding.top,
                        width: max(0, block.width - padding.left - padding.right),
                        height: caption
                    )
                }
                let text = CGRect(
                    x: block.minX + padding.left,
                    y: name.map { $0.maxY + 1 } ?? block.minY + padding.top,
                    width: quote.width,
                    height: quote.text.height
                )
                placedQuote = (block, name, text)
            }
            self.header = hasName
                ? CGRect(x: surface.minX, y: 0, width: surface.width, height: caption)
                : nil
            let footer = CGRect(
                x     : surface.minX,
                y     : surface.maxY + 6,
                width : surface.width,
                height: Self.footerActionHeight
            )
            self.footer = footer
            self.avatar = hasName
                ? CGRect(x: Self.gutter, y: top, width: Self.avatarSide, height: Self.avatarSide)
                : nil
            self.badge = hasBadge
                ? {
                    let side = (caption * 0.85).rounded()
                    return CGRect(
                        x     : footer.maxX - Self.footerInset - side,
                        y     : footer.midY - side / 2,
                        width : side,
                        height: side
                    )
                }()
                : nil
            self.height = max(footer.maxY, self.avatar?.maxY ?? 0).rounded(.up)

        case .card:
            let x = Self.column(rowWidth: rowWidth).start
            let inside = Self.documentPadding
            let textRect = CGRect(
                x: x,
                y: inside.height,
                width: limit,
                height: textSize.height
            )
            var totalHeight = textRect.maxY + inside.height
            if case .executionFailed(_, let suggestions) = item.kind,
               !suggestions.isEmpty {
                let chipHeight = max(26, (errorSuggestionSize?.height ?? 30).rounded(.up))
                let chipFrame = CGRect(
                    x: x,
                    y: textRect.maxY + 8,
                    width: limit,
                    height: chipHeight
                )
                placedErrorSuggestions = chipFrame
                totalHeight = chipFrame.maxY + inside.height
            }
            let surface = CGRect(
                x: x,
                y: 0,
                width: limit,
                height: totalHeight
            )
            self.surface = surface
            self.text = textRect
            self.header = nil
            self.footer = nil
            self.avatar = nil
            self.badge = nil
            self.height = surface.maxY.rounded(.up)

        case .interactiveBubble:
            let x = Self.column(rowWidth: rowWidth).start
            let height = max(44, (interactionSize?.height ?? 84).rounded(.up))
            let surface = CGRect(
                x: x,
                y: 0,
                width: limit,
                height: height
            )
            placedInteractionCard = surface
            self.surface = surface
            self.text = surface
            self.header = nil
            self.footer = nil
            self.avatar = nil
            self.badge = nil
            self.height = surface.maxY.rounded(.up)

        case .line:
            let x = Self.column(rowWidth: rowWidth).start
            let lineHeight = textSize.height + (blocks.count > 1 ? ToolCardMetrics.stepsInset : 0)
            var surface = CGRect(
                x: x,
                y: 0,
                width: limit,
                height: lineHeight
            )
            var rowHeight = surface.maxY
            if case .agentInteraction(let interaction) = item.kind,
               interaction.isResolved,
               !interaction.isCollapsed {
                let cardHeight = max(44, (interactionSize?.height ?? 84).rounded(.up))
                let card = CGRect(
                    x: x,
                    y: lineHeight + Self.interactionCardGap,
                    width: limit,
                    height: cardHeight
                )
                placedInteractionCard = card
                surface.size.height = card.maxY
                rowHeight = card.maxY
            }
            self.surface = surface
            self.text = CGRect(
                x: surface.minX,
                y: surface.minY,
                width: surface.width,
                height: textSize.height
            )
            self.header = nil
            self.footer = nil
            self.avatar = nil
            self.badge = nil
            self.height = rowHeight.rounded(.up)

        case .divider:
            let column = Self.column(rowWidth: rowWidth)
            let room = Self.dividerRoom
            let label = local.first?.size ?? .zero
            let surface = CGRect(
                x: column.start,
                y: 0,
                width: column.width,
                height: max(caption, label.height) + 8 + 2 * room
            )
            let textWidth = min(surface.width, label.width)
            self.surface = surface
            self.text = CGRect(
                x: (surface.midX - textWidth / 2).rounded(),
                y: 4 + room,
                width: textWidth,
                height: label.height
            )
            self.header = nil
            self.footer = nil
            self.avatar = nil
            self.badge = nil
            self.height = surface.maxY.rounded(.up)
        }

        self.interactionCard = placedInteractionCard
        self.errorSuggestions = placedErrorSuggestions
        self.quote = placedQuote?.block
        self.quoteName = placedQuote?.name
        self.quoteText = placedQuote?.text

        let origin = self.text.origin
        var frames: [CGRect] = []
        var texts: [CGRect] = []
        for (index, kind) in blocks.enumerated() {
            var frame = local[index].offsetBy(dx: origin.x, dy: origin.y)
            if Self.spansColumn(kind) { frame.size.width = max(frame.width, self.text.width) }
            let inset = insets[index]
            let width = Self.textWidthLimit(for: kind, in: item.kind, rowWidth: rowWidth, style: style)
            frames.append(frame)
            texts.append(
                CGRect(
                    x: frame.minX + inset.left,
                    y: frame.minY + inset.top,
                    width: width,
                    height: sizes[index].height
                )
            )
        }
        self.blocks = frames
        self.blockTexts = texts
    }

    static func isWide(_ block: PreparedBlock.Kind) -> Bool {
        switch block {
        case .code, .table: true
        default: false
        }
    }

    private static func spansColumn(_ block: PreparedBlock.Kind) -> Bool {
        switch block {
        case .code(_, true), .table, .rule, .toolSummary, .toolStep, .toolOutput: true
        default: false
        }
    }

    static func blockInsets(_ block: PreparedBlock.Kind, style: TranscriptStyle) -> NSEdgeInsets {
        switch block {
        case .code(_, true):
            NSEdgeInsets(
                top   : CodeLanguageStyle.headerHeight + CodeLanguageStyle.codeVerticalPadding,
                left  : CodeLanguageStyle.gutterWidth + 1 + CodeLanguageStyle.codeHorizontalPadding,
                bottom: CodeLanguageStyle.codeVerticalPadding,
                right : CodeLanguageStyle.codeHorizontalPadding
            )
        case .quote:
            NSEdgeInsets(top: 0, left: 14, bottom: 0, right: 0)
        case .toolSummary:
            NSEdgeInsets(
                top: ToolCardMetrics.headerVertical,
                left: ToolCardMetrics.textInset,
                bottom: ToolCardMetrics.headerVertical,
                right: ToolCardMetrics.trailingInset
            )
        case .toolStep:
            NSEdgeInsets(
                top: ToolCardMetrics.stepVertical,
                left: ToolCardMetrics.textInset,
                bottom: ToolCardMetrics.stepVertical,
                right: ToolCardMetrics.trailingInset
            )
        case .toolOutput:
            NSEdgeInsets(
                top: ToolCardMetrics.boxMargin.top + ToolCardMetrics.boxPadding.height,
                left: ToolCardMetrics.boxMargin.left + ToolCardMetrics.boxPadding.width,
                bottom: ToolCardMetrics.boxMargin.bottom + ToolCardMetrics.boxPadding.height,
                right: ToolCardMetrics.boxMargin.right + ToolCardMetrics.boxPadding.width
            )
        default:
            NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        }
    }

    private static func spacing(after previous: PreparedBlock.Kind, before next: PreparedBlock.Kind) -> CGFloat {
        switch (previous, next) {
        case (.code(_, false), .code(_, false)): 0
        case (.toolSummary, _): ToolCardMetrics.stepsInset
        case (.toolStep, _), (.toolOutput, _): 0
        case (_, .heading): blockSpacing + 4
        default: blockSpacing
        }
    }

    enum Shape { case bubble, interactiveBubble, document, card, line, divider }

    static func shape(of kind: TranscriptItem.Kind) -> Shape {
        switch kind {
        case .personMessage, .thinking: .bubble
        case .agentInteraction(let interaction):
            interaction.isResolved ? .line : .interactiveBubble
        case .assistantReply: .document
        case .executionFailed: .card
        case .toolRun: .line
        case .daySeparator, .contextSeparator, .executionInterrupted, .activityNotShown: .divider
        }
    }

    static func isLong(_ kind: TranscriptItem.Kind) -> Bool {
        switch kind {
        case .personMessage(let text, _, _), .assistantReply(let text, _):
            text.count > 280 || text.contains("\n\n")
        default:
            false
        }
    }

    private static func surfaceLimit(
        for kind: TranscriptItem.Kind,
        rowWidth: CGFloat,
        isWide: Bool
    ) -> CGFloat {
        let column = column(rowWidth: rowWidth).width
        let share = shape(of: kind) == .bubble && !isWide ? bubbleShare : 1
        return max(60, (column * share).rounded(.down))
    }
}
#endif
