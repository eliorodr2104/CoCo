#if os(macOS)
import AppKit
import Synchronization

/// Builds each row's `PreparedText` and measures every block off the main thread using TextKit 1.
nonisolated enum RowPreparation {

    struct Result: Sendable {
        let rows: [PreparedRow]
        let measured: [LayoutMeasurementCache.Key: CGSize]
    }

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
        errorSuggestionSizes: [TranscriptItem.ID: CGSize] = [:]
    ) async -> Result {
        var measured: [LayoutMeasurementCache.Key: CGSize] = [:]
        let rows = items.map { item in
            let shelf = attachmentsFolder.flatMap { AttachmentShelf(of: item, in: $0) }
            let shown = shelf == nil ? item : AttachmentShelf.words(of: item)
            var text = preparedText(
                for: shown,
                assistantName: assistantName,
                pipeline: pipeline
            )
            if let shelf { text = PreparedText(blocks: [shelf.block] + text.blocks) }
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
            let quotes = item.quotes.map { quote in
                quoteSize(
                    quote,
                    lines: quoteLines(among: item.quotes),
                    of: item.kind,
                    rowWidth: width,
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
        lines: Int,
        of kind: TranscriptItem.Kind,
        rowWidth: CGFloat,
        style: TranscriptStyle,
        cache: LayoutMeasurementCache,
        measured: inout [LayoutMeasurementCache.Key: CGSize]
    ) -> RowQuote.Size {
        let limit = RowGeometry.quoteWidthLimit(for: kind, rowWidth: rowWidth, style: style)
        func size(of text: NSAttributedString, lines: Int) -> CGSize {
            var content = PreparedBlock(kind: .quote)
            content.append(text.string, role: .caption)
            let key = LayoutMeasurementCache.Key(content: content, width: limit, style: style, lines: lines)
            if let known = cache.size(for: key) ?? measured[key] { return known }
            let size = measure(text, width: limit, maximumLines: lines)
            measured[key] = size
            return size
        }
        return RowQuote.Size(
            text: size(of: quoteExcerpt(quote, style: style), lines: lines),
            width: limit,
            note: quote.note.map { size(of: quoteNote($0, style: style), lines: 0) }
        )
    }

    /// Several quotes keep to a line each, so the message under them stays in sight.
    static func quoteLines(among quotes: [MessageQuote]) -> Int {
        quotes.count > 1 ? 1 : RowGeometry.quoteLines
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

    static func quoteExcerpt(
        _ quote: MessageQuote,
        style: TranscriptStyle,
        color: NSColor = TranscriptColors.quoteText
    ) -> NSAttributedString {
        NSAttributedString(
            string: quote.excerpt,
            attributes: [
                .font: style.textFont(ofSize: style.quotePointSize),
                .foregroundColor: color,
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
                return CGSize(width: used.width.rounded(.up), height: used.height.rounded(.up))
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
            guard interaction.isResolved else { return PreparedText() }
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
        case .executionFailed(let reason, _):
            var titleBlock = PreparedBlock(kind: .text)
            titleBlock.append(TranscriptWording.failed(by: assistantName), role: .alert)
            guard !reason.isEmpty else {
                return PreparedText(blocks: [titleBlock])
            }
            var bodyBlock = PreparedBlock(kind: .text)
            bodyBlock.append(reason, role: .detail)
            return PreparedText(blocks: [titleBlock, bodyBlock])
        case .executionInterrupted(let note):
            return PreparedText(TranscriptWording.stopped(note: note), role: .caption)
        case .activityNotShown:
            return PreparedText(TranscriptWording.activityNotShown, role: .caption)
        }
    }

    /// The line itself, then with the line open one block per step and one for each step's box.
    private static func toolLine(
        _ steps   : [ToolStep],
        isExpanded: Bool,
        ending    : TranscriptItem.TurnEnding?
    ) -> PreparedText {
        var blocks: [PreparedBlock] = []
        if let step = ending == nil ? steps.last : steps.count == 1 ? steps[0] : nil {
            blocks.append(stepLine(step, kind: .toolSummary, isLive: ending == nil))
        } else {
            var summary = PreparedBlock(kind: .toolSummary)
            summary.append(TranscriptWording.toolSummary(steps, ending: ending), role: .toolTitle)
            blocks.append(summary)
        }
        guard isExpanded else { return PreparedText(blocks: blocks) }

        for (index, step) in steps.enumerated() {
            // The line above already says all of a single step but what is in its box.
            if steps.count > 1 || !step.hasBox {
                blocks.append(stepLine(step, kind: .toolStep(index: index), isLive: step.state == .running))
            }
            if step.hasBox {
                blocks.append(stepBox(step, index: index))
            }
        }
        return PreparedText(blocks: blocks)
    }

    private static func stepLine(
        _ step: ToolStep,
        kind  : PreparedBlock.Kind,
        isLive: Bool
    ) -> PreparedBlock {
        var block = PreparedBlock(kind: kind)
        // Under the header the icon alone says it is a thought.
        if step.kind != .thought || kind == .toolSummary {
            block.append(step.label(isLive: isLive), role: .toolCaption)
            block.append(step.kind == .thought ? "  " : " ", role: .toolCaption)
        }
        if kind != .toolSummary, step.showsCommandInBox {
            if step.state != .failed { block.append("command", role: .toolCaption) }
            return block
        }
        if step.kind == .thought, kind != .toolSummary {
            block.append(step.name, role: .toolThought)
            return block
        }
        block.append(step.name, role: step.isCode ? .toolTarget : kind == .toolSummary ? .toolTitle : .toolCaption)
        if let place = step.place {
            block.append("  \(place)", role: .toolPlace)
        }
        return block
    }

    private static func stepBox(_ step: ToolStep, index: Int) -> PreparedBlock {
        var block = PreparedBlock(kind: .toolOutput(index: index))
        if step.showsCommandInBox {
            block.append("$ ", role: .toolOutput)
            block.append(step.target, role: .toolTarget)
        }
        if let output = step.shownOutput {
            if step.showsCommandInBox { block.append("\n", role: .toolOutput) }
            block.append(output, role: .toolOutput)
        }
        return block
    }
}
#endif
