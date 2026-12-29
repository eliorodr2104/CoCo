#if os(macOS)
import AppKit

/// Computes the flipped-coordinate geometry of every part of a transcript row.
/// Shared between off-main-thread measurement and on-main-thread drawing.
nonisolated struct RowGeometry: Sendable, Hashable {

    static let gutter: CGFloat = 16
    static let avatarSide: CGFloat = 28
    static let cardPadding = CGSize(width: 12, height: 8)
    static let blockSpacing: CGFloat = 8
    static let ruleHeight: CGFloat = 17
    /// The width a finished code block's text is measured at: its lines never wrap.
    static let codeMeasureWidth: CGFloat = 100_000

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
    let quotes: [RowQuote]

    static let quoteLines = 2
    static let footerInset: CGFloat = 8
    static let footerActionHeight: CGFloat = 22

    static let columnMaxWidth: CGFloat = ConversationLayout.columnWidth
    static let columnMargin: CGFloat = 24
    static let bubbleShare: CGFloat = 0.78
    static let bubblePadding = CGSize(width: 16, height: 11)
    static let documentPadding = CGSize(width: 0, height: 2)
    static let dividerRoom: CGFloat = 6
    /// A long notice is a few short lines in the middle, rather than one from edge to edge and a bit.
    static let noticeMaxWidth: CGFloat = 460
    static let handoffMarkSide: CGFloat = 14
    /// The room the logo of who goes on with the chat takes before its name.
    static let handoffLead: CGFloat = handoffMarkSide + 7

    static func handoffMark(beside text: CGRect) -> CGRect {
        CGRect(
            x     : text.minX - handoffLead,
            y     : (text.midY - handoffMarkSide / 2).rounded(),
            width : handoffMarkSide,
            height: handoffMarkSide
        )
    }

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
        let insets = blockInsets(block, in: kind, style: style)
        let limit  = max(40, column - insets.left - insets.right).rounded(.down)
        if case .notice = block { return min(limit, noticeMaxWidth) }
        return limit
    }

    static func quoteWidthLimit(
        for kind: TranscriptItem.Kind,
        rowWidth: CGFloat,
        style: TranscriptStyle
    ) -> CGFloat {
        max(40, textWidthLimit(for: kind, rowWidth: rowWidth, style: style) - RowQuote.indent).rounded(.down)
    }

    /// The Copy button of a code box's header, or the smaller one at the end of a tool's output.
    static func copyControl(in block: CGRect, kind: PreparedBlock.Kind) -> CGRect {
        if kind.step != nil {
            let box  = ToolLineMetrics.box(in: block)
            let side = ToolLineMetrics.copySide
            return CGRect(x: box.maxX - side - 7, y: box.minY + 7, width: side, height: side)
        }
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
        quotes: [RowQuote.Size] = [],
        interactionSize: CGSize? = nil,
        errorSuggestionSize: CGSize? = nil
    ) {
        self.rowWidth = rowWidth
        let insets = blocks.map { Self.blockInsets($0, in: item.kind, style: style) }

        var local: [CGRect] = []
        var stackWidth: CGFloat = 0
        var stackHeight: CGFloat = 0
        for (index, (kind, size)) in zip(blocks, sizes).enumerated() {
            if index > 0 {
                let extraGap: CGFloat
                if case .executionFailed = item.kind, index == 1 {
                    extraGap = 2
                } else {
                    extraGap = 0
                }
                stackHeight += Self.spacing(after: blocks[index - 1], before: kind, in: item.kind) + extraGap
            }
            let inset = insets[index]
            let height = kind == .rule ? Self.ruleHeight : size.height + inset.top + inset.bottom
            // Code wider than its box runs past it, and the box stays in the column.
            let width = kind.isCompleteCode
                ? min(size.width, Self.textWidthLimit(for: kind, in: item.kind, rowWidth: rowWidth, style: style))
                : size.width
            let frame = CGRect(
                x: 0,
                y: stackHeight,
                width: width + inset.left + inset.right,
                height: height
            )
            local.append(frame)
            stackWidth = max(stackWidth, frame.width)
            stackHeight = frame.maxY
        }

        let textSize = CGSize(width: stackWidth, height: stackHeight)
        let isWide = blocks.contains(where: Self.isWide)
        let caption = style.captionLineHeight
        let limit = Self.surfaceLimit(for: item.kind, rowWidth: rowWidth, isWide: isWide)
        let isPerson: Bool
        if case .personMessage = item.kind { isPerson = true } else { isPerson = false }

        var placedQuotes: [RowQuote] = []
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
            // A message that says it all in its quotes ends with them.
            let isBare = textSize.height == 0 && !quotes.isEmpty
            let room = quotes.reduce(0) { $0 + $1.height } - (isBare ? 2 * inside.height : 0)
            let content = max(
                textSize.width,
                (quotes.map { max($0.text.width, $0.note?.width ?? 0) }.max() ?? 0) + RowQuote.indent
            ) + 2 * inside.width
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
            placedQuotes = RowQuote.placed(quotes, in: surface, inset: inside.width)
            self.header = hasName
                ? CGRect(x: bubbleX, y: 0, width: width, height: caption)
                : nil
            // Room for the message's buttons, which come with the pointer, whatever it says at rest. It is the
            // column's width: a short bubble is narrower than they are.
            let footer = item.messageID == nil && !hasBadge ? nil : CGRect(
                x     : column.start,
                y     : surface.maxY + 2,
                width : column.width,
                height: Self.footerActionHeight
            )
            self.footer = footer
            self.avatar = hasName
                ? CGRect(x: Self.gutter, y: top, width: Self.avatarSide, height: Self.avatarSide)
                : nil
            self.badge = footer.flatMap { line in
                guard hasBadge else { return nil }
                let side = (caption * 0.85).rounded()
                return CGRect(x: line.maxX - Self.footerInset - side, y: line.midY - side / 2, width: side, height: side)
            }
            self.height = max(footer?.maxY ?? surface.maxY, self.avatar?.maxY ?? 0).rounded(.up)

        case .document:
            let hasHeader = !item.continuesGroup
            let hasName = hasHeader && style.showsAuthors
            let top = hasName ? caption + 2 : 0
            let inside = Self.documentPadding
            let column = Self.column(rowWidth: rowWidth)
            // A message that says it all in its quotes ends with them.
            let isBare = textSize.height == 0 && !quotes.isEmpty
            let room = quotes.reduce(0) { $0 + $1.height } - (isBare ? 2 * inside.height : 0)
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
            placedQuotes = RowQuote.placed(quotes, in: surface, inset: inside.width)
            self.header = hasName
                ? CGRect(x: surface.minX, y: 0, width: surface.width, height: caption)
                : nil
            let footer = CGRect(
                x     : surface.minX,
                y     : surface.maxY + 4,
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
            let lineHeight = textSize.height + (blocks.count > 1 ? ToolLineMetrics.stepsInset + ToolLineMetrics.outset : 0)
            let surface = CGRect(
                x: x,
                y: 0,
                width: limit,
                height: lineHeight
            )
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
            self.height = surface.maxY.rounded(.up)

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
            let lead = Self.lead(of: item.kind)
            let textWidth = min(surface.width - lead, label.width)
            self.surface = surface
            self.text = CGRect(
                x: (surface.midX - (textWidth - lead) / 2).rounded(),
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

        self.quotes = placedQuotes
        self.interactionCard = placedInteractionCard
        self.errorSuggestions = placedErrorSuggestions

        let origin = self.text.origin
        var frames: [CGRect] = []
        var texts: [CGRect] = []
        for (index, kind) in blocks.enumerated() {
            var frame = local[index].offsetBy(dx: origin.x, dy: origin.y)
            if Self.spansColumn(kind) { frame.size.width = max(frame.width, self.text.width) }
            let inset = insets[index]
            var width = Self.textWidthLimit(for: kind, in: item.kind, rowWidth: rowWidth, style: style)
            // Its lines are centred in the width of the longest.
            if case .notice = kind { width = frame.width }
            frames.append(frame)
            texts.append(
                CGRect(
                    x: frame.minX + inset.left,
                    y: frame.minY + inset.top,
                    width: kind.isCompleteCode ? max(width, sizes[index].width + 1) : width,
                    height: sizes[index].height
                )
            )
        }
        self.blocks = frames
        self.blockTexts = texts
    }

    /// `made` in a column `change` wider than it was made for, until it is made for that: what reaches to the column's end
    /// still does, and its words stay wrapped as they are.
    init(
        _ made      : RowGeometry,
        wider change: CGFloat,
        of kind     : TranscriptItem.Kind,
        blocks words: [PreparedBlock]
    ) {
        let shape = Self.shape(of: kind)
        /// How far what the row says moves, and how much wider the room for it gets.
        let shift : CGFloat
        let growth: CGFloat
        switch shape {
        case .bubble:
            // It ends with the column. A long one is as wide as it may be; a short one hugs its words, which stay as they are.
            let isWide = words.contains { Self.isWide($0.kind) }
            let isFull = isWide || Self.isLong(kind)
            let column = Self.column(rowWidth: made.rowWidth).width + change
            let was    = Self.surfaceLimit(for: kind, rowWidth: made.rowWidth, isWide: isWide)
            let limit  = Self.surfaceLimit(for: kind, rowWidth: column + 2 * Self.columnMargin, isWide: isWide)
            growth = (isFull && made.surface.width == was ? limit : min(made.surface.width, limit)) - made.surface.width
            shift  = change - growth
        case .divider:
            let middle = made.surface.midX + change / 2
            shift  = (middle - (made.text.width - Self.lead(of: kind)) / 2).rounded() - made.text.minX
            growth = 0
        case .document, .interactiveBubble, .card, .line:
            shift  = 0
            growth = change
        }
        func placed(_ frame: CGRect, by shift: CGFloat, wider growth: CGFloat = 0) -> CGRect {
            CGRect(x: frame.minX + shift, y: frame.minY, width: max(0, frame.width + growth), height: frame.height)
        }

        rowWidth = made.rowWidth + change
        height   = made.height
        header   = made.header.map { placed($0, by: shift, wider: growth) }
        footer   = made.footer.map { placed($0, by: 0, wider: change) }
        avatar   = made.avatar
        surface  = shape == .divider ? placed(made.surface, by: 0, wider: change) : placed(made.surface, by: shift, wider: growth)
        interactionCard  = made.interactionCard.map { placed($0, by: shift, wider: growth) }
        errorSuggestions = made.errorSuggestions.map { placed($0, by: shift, wider: growth) }
        let text = placed(made.text, by: shift, wider: growth)
        self.text = text
        blocks   = zip(made.blocks, words).map { frame, block in
            // A line that was cut where the room ends still is. What hugs its words keeps to them, and to the room.
            let isFull = Self.spansColumn(block.kind) || block.isCut && frame.width >= made.text.width
            return placed(frame, by: shift, wider: isFull ? growth : min(0, text.width - frame.width))
        }
        // The columns of a table share the width, whatever is in them, and a line is cut where it ends: both are laid
        // out for each.
        blockTexts = zip(made.blockTexts, words).map { frame, block in
            let isTable = if case .table = block.kind { true } else { false }
            return placed(frame, by: shift, wider: isTable || block.isCut ? growth : 0)
        }
        badge    = made.badge.map { placed($0, by: change) }
        quotes   = made.quotes.map { quote in
            RowQuote(
                band: placed(quote.band, by: shift, wider: growth),
                bar : placed(quote.bar, by: shift),
                text: placed(quote.text, by: shift),
                note: quote.note.map { placed($0, by: shift) }
            )
        }
    }

    /// The room before a divider's words for a logo, which is centred with them.
    private static func lead(of kind: TranscriptItem.Kind) -> CGFloat {
        if case .providerChanged = kind { handoffLead } else { 0 }
    }

    static func isWide(_ block: PreparedBlock.Kind) -> Bool {
        switch block {
        case .code, .table: true
        default: false
        }
    }

    private static func spansColumn(_ block: PreparedBlock.Kind) -> Bool {
        switch block {
        case .code(_, _, true), .table, .rule, .toolHeader, .toolOutput, .git, .toolFooter, .toolActions, .planStep: true
        default: false
        }
    }

    static func blockInsets(
        _ block: PreparedBlock.Kind,
        in item: TranscriptItem.Kind,
        style  : TranscriptStyle
    ) -> NSEdgeInsets {
        let pad = ToolLineMetrics.boxPadding
        func boxed(top: CGFloat, bottom: CGFloat, right: CGFloat = 0) -> NSEdgeInsets {
            NSEdgeInsets(top: top, left: ToolLineMetrics.textInset + pad, bottom: bottom, right: pad + right)
        }
        return switch block {
        case .code(_, _, true):
            NSEdgeInsets(
                top   : CodeLanguageStyle.headerHeight + CodeLanguageStyle.codeVerticalPadding,
                left  : CodeLanguageStyle.gutterWidth + 1 + CodeLanguageStyle.codeHorizontalPadding,
                bottom: CodeLanguageStyle.codeVerticalPadding,
                right : CodeLanguageStyle.codeHorizontalPadding
            )
        case .quote:
            NSEdgeInsets(top: 3, left: 16, bottom: 3, right: 0)
        case .toolSummary:
            NSEdgeInsets(
                top: ToolLineMetrics.headerVertical,
                left: ToolLineMetrics.textInset,
                bottom: ToolLineMetrics.headerVertical,
                right: ToolLineMetrics.trailingInset
            )
        case .toolStep:
            NSEdgeInsets(
                top: ToolLineMetrics.stepVertical,
                left: ToolLineMetrics.textInset,
                bottom: ToolLineMetrics.stepVertical,
                right: ToolLineMetrics.trailingInset
            )
        case .planHeader:
            NSEdgeInsets(top: ToolLineMetrics.stepVertical, left: ToolLineMetrics.textInset, bottom: ToolLineMetrics.stepVertical, right: 0)
        case .planStep:
            NSEdgeInsets(
                top   : ToolLineMetrics.stepVertical,
                left  : ToolLineMetrics.textInset,
                bottom: ToolLineMetrics.stepVertical,
                right : ToolLineMetrics.planTrailing
            )
        case .planDetail:
            NSEdgeInsets(top: 0, left: ToolLineMetrics.textInset, bottom: 10, right: ToolLineMetrics.planTrailing)
        case .toolCommand: boxed(top: 10, bottom: 10, right: ToolLineMetrics.controlsRoom)
        case .toolHeader:  boxed(top: 10, bottom: 10, right: ToolLineMetrics.controlsRoom)
        case .toolOutput:  boxed(top: 10, bottom: 12)
        case .git:         boxed(top: 10, bottom: 12)
        case .toolFooter:  boxed(top: 10, bottom: 10)
        case .toolActions: boxed(top: ToolLineMetrics.actionsHeight / 2, bottom: ToolLineMetrics.actionsHeight / 2)
        default:
            NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        }
    }

    /// An answer is read down the page, so a heading stands clear of what came before and close to what it is
    /// about. A bubble keeps its few lines together.
    private static func spacing(
        after previous: PreparedBlock.Kind,
        before next   : PreparedBlock.Kind,
        in item       : TranscriptItem.Kind
    ) -> CGFloat {
        switch (previous, next) {
        case (.code(_, _, false), .code(_, _, false)): return 0
        case (.toolSummary, _):                        return ToolLineMetrics.stepsInset
        case (.toolStep, .toolStep):                   return 0
        case (.planHeader, _), (.planStep, _), (.planDetail, _): return 0
        case (.toolStep, _):                           return ToolLineMetrics.boxGap
        case (.toolCommand, let next) where next.isOutcome: return ToolLineMetrics.boxesGap
        case (.toolCommand, _):                        return ToolLineMetrics.stepGap
        case (let previous, let next) where previous.isOutcome: return next.isOutcome ? 0 : ToolLineMetrics.stepGap
        default:                                       break
        }
        guard shape(of: item) == .document else { return blockSpacing }

        return switch (previous, next) {
        case (.heading, .heading):      8
        case (_, .heading(let level)):  level < 3 ? 22 : 16
        case (.heading, let next) where isWide(next): 10
        case (.heading, _):             6
        case (.rule, _), (_, .rule):    8
        default:                        12
        }
    }

    enum Shape { case bubble, interactiveBubble, document, card, line, divider }

    static func shape(of kind: TranscriptItem.Kind) -> Shape {
        switch kind {
        case .personMessage: .bubble
        case .agentInteraction(let interaction):
            interaction.isCollapsed ? .line : .interactiveBubble
        case .assistantReply: .document
        case .executionFailed, .plan: .card
        case .toolRun, .thinking, .turnEnded: .line
        case .daySeparator, .contextSeparator, .providerChanged, .notice, .activityNotShown: .divider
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
