import Foundation

/// Prepared row bundle built off the main thread and consumed by `TranscriptCell`.
nonisolated struct PreparedRow: Sendable {
    let item: TranscriptItem
    let text: PreparedText
    let geometry: RowGeometry

    /// The row as it is shown `width` wide until it is made for that.
    func placed(in width: CGFloat) -> PreparedRow {
        guard width > 0, abs(width - geometry.rowWidth) >= 0.5 else { return self }

        return PreparedRow(
            item    : item,
            text    : text,
            geometry: RowGeometry(geometry, wider: width - geometry.rowWidth, of: item.kind, blocks: text.blocks)
        )
    }

    /// What an action that copies puts on the pasteboard.
    func copyText(of action: RowAction) -> String? {
        switch action {
        case .copyBlock(let index):
            return copyText(ofBlock: index)
        case .copyMessage:
            return item.copyText
        case .copyError(let index):
            guard case .toolRun(let steps, _, _, _) = item.kind, steps.indices.contains(index) else { return nil }

            return steps[index].failureText
        default:
            return nil
        }
    }

    /// What a block's Copy button puts on the pasteboard: the code, a tool's command as it was run, or all it
    /// printed, of which the row shows only the end.
    func copyText(ofBlock index: Int) -> String? {
        guard text.blocks.indices.contains(index) else { return nil }

        let block = text.blocks[index]
        guard case .toolRun(let steps, _, _, _) = item.kind, let step = block.kind.step, steps.indices.contains(step) else {
            return block.string
        }
        if case .toolCommand = block.kind { return steps[step].target }
        return steps[step].failureText ?? block.string
    }

    /// Who a piece of the row is from: a message, or the tool line itself.
    private var origin: (id: UUID, author: UUID?)? {
        switch item.id {
        case .message(let id): (id, item.authorID)
        case .toolRun(let id): (id, item.authorID ?? id)
        default:               nil
        }
    }

    /// The box at `index`, or the characters `range` of the row, as a block for the message being written.
    func piece(ofBlock index: Int, range: NSRange? = nil) -> MessageQuote? {
        guard text.blocks.indices.contains(index), let origin else { return nil }

        let words: String? = if let range {
            PreparedText.plain((text.string as NSString).substring(with: range))
        } else {
            copyText(ofBlock: index)
        }
        guard let words = words?.trimmingCharacters(in: .whitespacesAndNewlines), !words.isEmpty else { return nil }

        let kind: MessageQuote.Kind = switch text.blocks[index].kind {
        case .code(let language, let file, _): .code(language: language, file: file)
        case .toolCommand:                     .command
        case .toolHeader, .toolOutput, .git, .toolFooter, .toolActions: .output
        default:                               .excerpt
        }

        return MessageQuote(messageID: origin.id, authorID: origin.author, text: words, kind: kind)
    }

    /// The step at `index` that failed, whole, with what to ask about it.
    func failure(ofStep index: Int) -> MessageQuote? {
        guard case .toolRun(let steps, _, _, _) = item.kind, steps.indices.contains(index), let origin else { return nil }

        let step = steps[index]
        return MessageQuote(
            messageID: origin.id,
            authorID : origin.author,
            text     : [step.kind == .command ? step.target : step.line, step.failureText].compactMap(\.self).joined(separator: "\n"),
            kind     : .failure(title: step.kind == .command ? step.command.line : step.line, exitCode: step.exitCode),
            note     : ToolFailure.request
        )
    }

}
