import Foundation

/// Explicit actions a transcript row exposes to click, keyboard focus and VoiceOver.
nonisolated enum RowAction: Sendable, Hashable {

    case copyBlock(index: Int)
    case openLink(destination: String, block: Int, range: NSRange)
    case openQuote(index: Int)
    case openAttachment(block: Int, tile: Int)
    /// What can be done about a tool's step that failed.
    case copyError(step: Int)
    case askToFix(step: Int)
    /// Puts a box of the row, code or a tool's, in the message being written.
    case addPiece(block: Int)
    /// Shows a step of a plan whole, or closes it.
    case togglePlanStep(index: Int)
    /// What can be done with a whole message.
    case copyMessage
    case reply
    case replay
    case fork

    static let message: [RowAction] = [.copyMessage, .reply, .replay, .fork]

    static func actions(in row: PreparedRow) -> [RowAction] {
        row.item.quotes.indices.map { .openQuote(index: $0) } + actions(in: row.text) + failures(in: row) + planSteps(in: row)
            + (row.item.messageID == nil ? [] : message)
    }

    private static func planSteps(in row: PreparedRow) -> [RowAction] {
        if case .plan(let steps, _, _) = row.item.kind { steps.indices.map { .togglePlanStep(index: $0) } } else { [] }
    }

    /// The buttons at the end of the boxes of the steps that failed.
    private static func failures(in row: PreparedRow) -> [RowAction] {
        guard case .toolRun(let steps, _, _, _) = row.item.kind else { return [] }

        return row.text.blocks.flatMap { block -> [RowAction] in
            if case .toolActions(let step) = block.kind { failureActions(of: steps[step], at: step) } else { [] }
        }
    }

    static func failureActions(of step: ToolStep, at index: Int) -> [RowAction] {
        (step.failureText == nil ? [] : [.copyError(step: index)]) + [.askToFix(step: index)]
    }

    /// Whether running it puts something on the pasteboard, which its button then says.
    var copies: Bool {
        switch self {
        case .copyBlock, .copyError, .copyMessage: true
        default: false
        }
    }

    /// The icon of an action that has a button of its own.
    var symbolName: String {
        switch self {
        case .askToFix: "wrench.adjustable"
        case .addPiece: "circle.grid.2x2.fill"
        case .reply:    "arrowshape.turn.up.left"
        case .replay:   "arrow.clockwise"
        case .fork:     "arrow.triangle.branch"
        default:        "doc.on.doc"
        }
    }

    static func actions(in text: PreparedText) -> [RowAction] {
        var actions: [RowAction] = []
        for (index, block) in text.blocks.enumerated() {
            if block.isCopyable { actions += [.copyBlock(index: index), .addPiece(block: index)] }
            if case .attachments(let shelf) = block.kind { actions += shelf.actions(block: index) }
            var open: (destination: String, range: NSRange)?
            for run in block.runs {
                if let link = run.link, let current = open, current.destination == link,
                   NSMaxRange(current.range) == run.range.location {
                    open = (link, NSUnionRange(current.range, run.range))
                    continue
                }
                if let current = open {
                    actions.append(.openLink(destination: current.destination, block: index, range: current.range))
                }
                open = run.link.map { ($0, run.range) }
            }
            if let current = open {
                actions.append(.openLink(destination: current.destination, block: index, range: current.range))
            }
        }
        return actions
    }

    /// A web or mail address. Files are only ever opened as a `FileReference`.
    static func openableURL(_ destination: String) -> URL? {
        guard let url = URL(string: destination),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto"].contains(scheme) else {
            return nil
        }
        return url
    }
}
