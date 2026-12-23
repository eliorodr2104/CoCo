import Foundation

/// Prepared row bundle built off the main thread and consumed by `TranscriptCell`.
nonisolated struct PreparedRow: Sendable {
    let item: TranscriptItem
    let text: PreparedText
    let geometry: RowGeometry

    /// What a block's Copy button puts on the pasteboard: the code, or a tool's command and all it printed, of
    /// which the row shows only the end.
    func copyText(ofBlock index: Int) -> String? {
        guard text.blocks.indices.contains(index) else { return nil }

        if case .toolOutput(let step) = text.blocks[index].kind, case .toolRun(let steps, _, _, _) = item.kind,
           steps.indices.contains(step) {
            return steps[step].boxText
        }
        return text.blocks[index].string
    }
}
