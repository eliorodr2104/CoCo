#if os(macOS)
import AppKit

nonisolated extension RowPreparation {

    /// The box of an edit: how many lines it changed, and the first of them.
    static func diffBlocks(_ diff: ToolDiff, index: Int) -> [PreparedBlock] {
        var header = PreparedBlock(kind: .toolHeader(index: index))
        header.append("Changes", role: .toolTitle)
        appendCounts(added: diff.added, removed: diff.removed, to: &header)

        var body = PreparedBlock(kind: .toolOutput(index: index))
        // The line over the box names a single file already.
        let isNamed = diff.lines.count { $0.kind == .file } > 1
        let lines   = diff.lines.filter { isNamed || $0.kind != .file }
        for line in lines.prefix(ToolDiff.shownLines) {
            if body.length > 0 { body.append("\n", role: .toolOutput) }
            switch line.kind {
            case .file:     body.append(line.text, role: .toolTarget)
            case .gap:      body.append("⋯", role: .toolOutput)
            case .context:  body.append("  \(line.text)", role: .toolOutput)
            case .addition: body.append("+ \(line.text)", role: .gitAdded)
            case .deletion: body.append("− \(line.text)", role: .gitRemoved)
            }
        }
        let rest = lines.dropFirst(ToolDiff.shownLines).count { $0.kind != .file && $0.kind != .gap } + diff.leftOut
        if rest > 0 { body.append("\n… \(rest) more \(rest == 1 ? "line" : "lines")", role: .toolArguments) }
        return body.length > 0 ? [header, body] : [header]
    }

    static func appendCounts(
        added   : Int,
        removed : Int,
        to block: inout PreparedBlock
    ) {
        if added > 0 { block.append("   +\(added)", role: .gitAdded) }
        if removed > 0 { block.append("   −\(removed)", role: .gitRemoved) }
    }
}
#endif
