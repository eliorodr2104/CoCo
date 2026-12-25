#if os(macOS)
import AppKit

nonisolated extension RowPreparation {

    /// The line itself, then with the line open one block per step and what each step has under it.
    static func toolLine(
        _ steps   : [ToolStep],
        isExpanded: Bool,
        ending    : TranscriptItem.TurnEnding?
    ) -> PreparedText {
        var blocks: [PreparedBlock] = []
        if let step = ending == nil ? steps.last : steps.count == 1 ? steps[0] : nil {
            blocks.append(stepLine(step, kind: .toolSummary, isLive: ending == nil))
        } else {
            var summary = PreparedBlock(kind: .toolSummary)
            let clauses = TranscriptWording.toolSummary(steps, ending: ending).components(separatedBy: " · ")
            for (index, clause) in clauses.enumerated() {
                if index > 0 { summary.append(" · ", role: .toolCaption) }
                summary.append(clause, role: clause.hasSuffix(" failed") ? .toolAlert : .toolTitle)
            }
            let diffs = steps.compactMap(\.diff)
            appendCounts(
                added  : diffs.reduce(0) { $0 + $1.added },
                removed: diffs.reduce(0) { $0 + $1.removed },
                to     : &summary
            )
            blocks.append(summary)
        }
        guard isExpanded else { return PreparedText(blocks: blocks) }

        for (index, step) in steps.enumerated() {
            // The line above already says all of a single step but what is in its box.
            if steps.count > 1 || !step.hasBox {
                blocks.append(stepLine(step, kind: .toolStep(index: index), isLive: step.state == .running))
            }
            if step.hasBox { blocks += stepBox(step, index: index) }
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
            block.append(step.label(isLive: isLive), role: step.state == .failed ? .toolAlert : .toolCaption)
            block.append(step.kind == .thought || step.state == .failed ? "  " : " ", role: .toolCaption)
        }
        if step.kind == .thought, kind != .toolSummary {
            block.append(step.name, role: .toolThought)
            return block
        }
        if step.kind == .thought {
            // One line has room for its start only.
            block.append(String(step.name.prefix(400)).replacing(/\s+/, with: " "), role: .toolTitle)
            return block
        }
        guard step.kind == .command else {
            block.append(step.name, role: step.isCode ? .toolTarget : kind == .toolSummary ? .toolTitle : .toolCaption)
            if let place = step.place { block.append("  \(place)", role: .toolPlace) }
            if let diff = step.diff { appendCounts(added: diff.added, removed: diff.removed, to: &block) }
            return block
        }

        let command = step.command
        let line    = command.line
        let title   = command.title
        // Written whole right under it, its name is enough here.
        if kind != .toolSummary, step.showsCommandInBox {
            block.append(title, role: .toolTarget)
        } else if let range = line.range(of: title) {
            block.append(String(line[..<range.lowerBound]), role: .toolArguments)
            block.append(title, role: .toolTarget)
            block.append(String(line[range.upperBound...]), role: .toolArguments)
        } else {
            block.append(line, role: .toolTarget)
        }
        if let summary = step.report?.summary, !summary.isEmpty { block.append("   \(summary)", role: .toolPlace) }
        return block
    }

    /// The command as it is best read, and in a box of its own what came of it.
    private static func stepBox(_ step: ToolStep, index: Int) -> [PreparedBlock] {
        var blocks: [PreparedBlock] = []
        if step.showsCommandInBox {
            var command = PreparedBlock(kind: .toolCommand(index: index))
            command.append("$ ", role: .toolOutput)
            append(step.command.formatted, to: &command)
            blocks.append(command)
        }
        if let diff = step.diff { return diffBlocks(diff, index: index) }
        if let report = step.report { return blocks + gitBlocks(report, graph: step.graph, index: index) }

        let outcome = step.output.map { ToolOutcome($0, isFailure: step.state == .failed) }
        guard outcome != nil || step.state == .failed else {
            guard let graph = step.graph else { return blocks }

            // A command that says nothing when it goes well, as `git tag`.
            var header = PreparedBlock(kind: .toolHeader(index: index))
            header.append("History", role: .toolTitle)
            return blocks + [header, graphBlock(graph, index: index)]
        }

        blocks.append(header(of: step, outcome: outcome, index: index))
        let actions = step.state == .failed ? [PreparedBlock(kind: .toolActions(index: index))] : []
        guard let outcome else { return blocks + actions }

        var body = PreparedBlock(kind: .toolOutput(index: index))
        if outcome.hidden > 0 {
            body.append("… \(outcome.hidden) earlier \(outcome.hidden == 1 ? "line" : "lines")\n", role: .toolArguments)
        }
        for (number, line) in outcome.lines.enumerated() {
            if number > 0 { body.append("\n", role: .toolOutput) }
            switch line.mark {
            case .passed:
                body.append("✓  ", role: .gitAdded)
                body.append(line.text, role: .toolOutput)
            case .failed:
                body.append(line.text, role: .toolError)
            case .plain:
                body.append(line.text, role: .toolOutput)
            }
        }
        if body.length > 0 { blocks.append(body) }
        if let graph = step.graph { blocks.append(graphBlock(graph, index: index)) }
        if let summary = outcome.summary {
            var footer = PreparedBlock(kind: .toolFooter(index: index))
            footer.append(summary, role: .toolTitle)
            blocks.append(footer)
        }
        return blocks + actions
    }

    /// How it went: the exit code and the reason of a failure, or what the output counts up to.
    private static func header(
        of step: ToolStep,
        outcome: ToolOutcome?,
        index  : Int
    ) -> PreparedBlock {
        var header = PreparedBlock(kind: .toolHeader(index: index))
        guard step.state != .failed else {
            header.append(step.failure?.headline(over: step.shownOutput) ?? (outcome == nil ? "The agent did not say why" : "Error"), role: .toolAlert)
            return header
        }
        header.append("Output", role: .toolTitle)
        if let outcome {
            if outcome.passed > 0 { header.append("   \(outcome.passed) passed", role: .gitAdded) }
            if outcome.failed > 0 { header.append("   \(outcome.failed) failed", role: .toolError) }
        }
        return header
    }

    private static func append(_ command: String, to block: inout PreparedBlock) {
        let source = command as NSString
        var cursor = 0
        for token in CodeTokenizer.tokens(in: command, language: "bash") {
            if token.range.location > cursor {
                block.append(source.substring(with: NSRange(location: cursor, length: token.range.location - cursor)), role: .toolTarget)
            }
            block.append(source.substring(with: token.range), role: .toolSyntax(token.kind))
            cursor = NSMaxRange(token.range)
        }
        block.append(source.substring(from: cursor), role: .toolTarget)
    }
}
#endif
