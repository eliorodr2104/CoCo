#if os(macOS)
import AppKit
import Synchronization

/// Builds each row's `PreparedText` and measures every block off the main thread using TextKit 1.
nonisolated enum RowPreparation {

    struct Result: Sendable {
        let rows: [PreparedRow]
        let measured: [LayoutMeasurementCache.Key: CGSize]
    }

    /// `before` are the rows there are now. One of them that says the same keeps its text, and those of `kept` are left
    /// just as they are, whatever they were made for.
    @concurrent
    static func prepare(
        _ items: [TranscriptItem],
        assistantName: String,
        width: CGFloat,
        style: TranscriptStyle,
        cache: LayoutMeasurementCache,
        pipeline: any MessageContentPipeline,
        attachmentsFolder: URL? = nil,
        interactionSizes: [UUID: CGSize] = [:],
        errorSuggestionSizes: [TranscriptItem.ID: CGSize] = [:],
        before: [PreparedRow] = [],
        keeping kept: Set<TranscriptItem.ID> = []
    ) async -> Result {
        let before = Dictionary(before.map { ($0.item.id, $0) }) { first, _ in first }
        var measured: [LayoutMeasurementCache.Key: CGSize] = [:]
        let rows = items.map { item in
            let same = before[item.id].flatMap { $0.item == item ? $0 : nil }
            if let same, kept.contains(item.id) { return same }

            let shelf = attachmentsFolder.flatMap { AttachmentShelf(of: item, in: $0) }
            let shown = shelf == nil ? item : AttachmentShelf.words(of: item)
            // What it says is the same at any width, and reading the patches and outputs of the tools takes longer than measuring.
            var text = same?.text ?? preparedText(
                for: shown,
                assistantName: assistantName,
                pipeline: pipeline
            )
            if same == nil, let shelf { text = PreparedText(blocks: [shelf.block] + text.blocks) }
            let sizes = text.blocks.map { block in
                let limit = block.isCompleteCode
                    ? RowGeometry.codeMeasureWidth
                    : RowGeometry.textWidthLimit(for: block.kind, in: item.kind, rowWidth: width, style: style)
                if case .attachments(let shelf) = block.kind { return shelf.size(width: limit) }
                let key = LayoutMeasurementCache.Key(content: block, width: limit, style: style)
                if let known = cache.size(for: key) ?? measured[key] { return known }
                let size = block.kind == .rule || block.string.isEmpty
                    ? .zero
                    : measure(block.attributed(style), width: CGFloat(key.width))
                measured[key] = size
                return size
            }
            let limit  = RowGeometry.quoteWidthLimit(for: item.kind, rowWidth: width, style: style)
            let quotes = zip(item.quotes, quoteExcerpts(item.quotes, width: limit, style: style)).map { quote, excerpt in
                quoteSize(
                    quote,
                    excerpt: excerpt,
                    width: limit,
                    style: style,
                    cache: cache,
                    measured: &measured
                )
            }
            let interactionSize: CGSize?
            if case .agentInteraction(let interaction) = item.kind, !interaction.isCollapsed {
                interactionSize = interactionSizes[interaction.id]
            } else {
                interactionSize = nil
            }
            return PreparedRow(
                item: item,
                text: text,
                geometry: RowGeometry(
                    item: shown,
                    rowWidth: width,
                    style: style,
                    blocks: text.blocks.map(\.kind),
                    sizes: sizes,
                    quotes: quotes,
                    interactionSize: interactionSize,
                    errorSuggestionSize: errorSuggestionSizes[item.id]
                )
            )
        }
        return Result(rows: rows, measured: measured)
    }

    private static func quoteSize(
        _ quote: MessageQuote,
        excerpt: (text: NSAttributedString, lines: Int),
        width limit: CGFloat,
        style: TranscriptStyle,
        cache: LayoutMeasurementCache,
        measured: inout [LayoutMeasurementCache.Key: CGSize]
    ) -> RowQuote.Size {
        func size(of text: NSAttributedString, lines: Int, role: PreparedText.Role = .caption) -> CGSize {
            var content = PreparedBlock(kind: .quote)
            content.append(text.string, role: role)
            let key = LayoutMeasurementCache.Key(content: content, width: limit, style: style, lines: lines)
            if let known = cache.size(for: key) ?? measured[key] { return known }
            let size = measure(text, width: limit, maximumLines: lines)
            measured[key] = size
            return size
        }
        // The same words in the fonts of code are of another size.
        var text = size(of: excerpt.text, lines: excerpt.lines, role: quote.anchor == nil ? .caption : .code)
        if quote.anchor != nil { text.height += RowQuote.codeGap }
        return RowQuote.Size(
            text: text,
            width: limit,
            note: quote.note.map { size(of: quoteNote($0, style: style), lines: 0) }
        )
    }

    /// The start of each quote, in no more lines than that, where 0 is as many as it has. Several keep to a line each, so the
    /// message under them stays in sight.
    static func quoteExcerpts(
        _ quotes: [MessageQuote],
        width: CGFloat,
        style: TranscriptStyle
    ) -> [(text: NSAttributedString, lines: Int)] {
        let isAlone = quotes.count == 1
        let marks   = CommentMark.marks(of: quotes)
        return quotes.map { quote in
            if let anchor = quote.anchor {
                (commentExcerpt(on: quote.text, at: anchor, mark: marks[quote.id], isAlone: isAlone, width: width, style: style), 0)
            } else {
                (quoteExcerpt(quote, style: style), isAlone ? RowGeometry.quoteLines : 1)
            }
        }
    }

    static func quoteNote(
        _ note: String,
        style: TranscriptStyle,
        color: NSColor = .labelColor
    ) -> NSAttributedString {
        NSAttributedString(
            string: note,
            attributes: [
                .font: style.textFont(ofSize: style.quotePointSize),
                .foregroundColor: color,
            ]
        )
    }

    private static func quoteExcerpt(
        _ quote: MessageQuote,
        style: TranscriptStyle
    ) -> NSAttributedString {
        NSAttributedString(
            string: quote.excerpt,
            attributes: [
                .font: style.textFont(ofSize: style.quotePointSize),
                .foregroundColor: TranscriptColors.quoteText,
            ]
        )
    }

    static func measure(
        _ text: NSAttributedString,
        width: CGFloat,
        maximumLines: Int = 0
    ) -> CGSize {
        measuring.withLock { _ in
            let (storage, manager, container) = textStack(text, width: width, maximumLines: maximumLines)
            return withExtendedLifetime(storage) {
                manager.ensureLayout(for: container)
                let used = manager.usedRect(for: container)
                // A line that is cut takes all its room, wherever its dots fall, so what is after it stays at the end of that.
                let isCut = manager.numberOfGlyphs > 0 && manager.truncatedGlyphRange(inLineFragmentForGlyphAt: 0).location != NSNotFound
                return CGSize(width: isCut ? width : used.width.rounded(.up), height: used.height.rounded(.up))
            }
        }
    }

    private static let measuring = Mutex(())

    static func textStack(
        _ text: NSAttributedString,
        width: CGFloat,
        maximumLines: Int = 0
    ) -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        if maximumLines > 0 {
            container.maximumNumberOfLines = maximumLines
            container.lineBreakMode = .byTruncatingTail
        }
        manager.usesFontLeading = true
        manager.backgroundLayoutEnabled = false
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        return (storage, manager, container)
    }

    static func preparedText(
        for item: TranscriptItem,
        assistantName: String,
        pipeline: any MessageContentPipeline
    ) -> PreparedText {
        switch item.kind {
        case .personMessage(let text, _, _):
            return pipeline.prepare(text, isOnAccent: true)
        case .assistantReply(let text, _):
            return pipeline.prepare(text, isOnAccent: false)
        case .toolRun(let steps, let isExpanded, let ending, _):
            return toolLine(steps, isExpanded: isExpanded, ending: ending)
        case .agentInteraction(let interaction):
            guard interaction.isCollapsed else { return PreparedText() }
            var summary = PreparedBlock(kind: .toolSummary)
            summary.append(interaction.headingText, role: .toolCaption)
            // "Denied" says it all; an approval says how far it goes.
            let isDenied = if case .denied = interaction.resolution { true } else { false }
            if !isDenied, let outcome = interaction.outcomeSummary, outcome != interaction.headingText {
                summary.append(" \(outcome)", role: .toolTitle)
            }
            let isCommand = interaction.isCommandPermission
            summary.append("  ", role: .toolCaption)
            summary.append(interaction.promptText, role: isCommand ? .toolTarget : .toolCaption)
            return PreparedText(blocks: [summary])
        case .thinking:
            var line = PreparedBlock(kind: .toolSummary)
            line.append(TranscriptWording.working(item), role: .toolCaption)
            return PreparedText(blocks: [line])
        case .daySeparator(let label):
            return PreparedText(label, role: .caption)
        case .contextSeparator(let change):
            return PreparedText(TranscriptWording.context(change, at: item.date), role: .caption)
        case .providerChanged(let handoff):
            return PreparedText(TranscriptWording.handoff(handoff), role: .caption)
        case .plan(let steps, let open, _):
            return plan(steps, open: open)
        case .notice(let text):
            return notice(NoticeLine(text))
        case .executionFailed(let reason, _):
            var titleBlock = PreparedBlock(kind: .text)
            titleBlock.append(TranscriptWording.failed(by: assistantName), role: .alert)
            var blocks = [titleBlock]
            if !reason.isEmpty { blocks.append(PreparedText(reason, role: .detail).blocks[0]) }
            if let turn = item.turn { blocks.append(PreparedText(turn.label, role: .toolCaption).blocks[0]) }
            return PreparedText(blocks: blocks)
        case .turnEnded(let status):
            return PreparedText(status.label, role: .toolCaption)
        case .activityNotShown:
            return PreparedText(TranscriptWording.activityNotShown, role: .caption)
        }
    }
}
#endif
