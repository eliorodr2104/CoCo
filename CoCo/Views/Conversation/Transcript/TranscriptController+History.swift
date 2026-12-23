#if os(macOS)
import Foundation

extension TranscriptController {

    /// A step of a tool line.
    struct StepKey: Hashable {
        let item : TranscriptItem.ID
        let index: Int
    }

    private nonisolated struct Wanted: Sendable {
        let item     : TranscriptItem.ID
        let index    : Int
        let history  : ToolStep.History
        let directory: URL
    }

    /// `items` with the commits its open Git steps are drawn with. They are read before the box is laid out, so
    /// it opens at its size, and once: a box that stays open keeps the history it was opened with.
    func addingHistories(to items: [TranscriptItem]) async -> [TranscriptItem] {
        guard let gitHistory else { return items }

        let wanted  = await Self.wanted(in: items, from: workingDirectory?())
        guard !wanted.isEmpty else { return items }

        let missing = wanted.filter { graphs[StepKey(item: $0.item, index: $0.index)] == nil }
        // A chat with every box open goes through few folders.
        for directory in Set(missing.map(\.directory)).prefix(4) {
            let history = await gitHistory(directory)
            for step in missing where step.directory == directory {
                let graph: GitGraph? = switch step.history {
                case .latest:            history?.graph
                case .listed(let hashes): history?.graph(of: hashes)
                }
                graphs.updateValue(graph, forKey: StepKey(item: step.item, index: step.index))
            }
        }
        let shown = Set(wanted.map { StepKey(item: $0.item, index: $0.index) })
        return items.map { item in
            guard case .toolRun(var steps, true, let ending, let duration) = item.kind else { return item }

            for index in steps.indices where shown.contains(StepKey(item: item.id, index: index)) {
                steps[index].graph = graphs[StepKey(item: item.id, index: index)] ?? nil
            }
            return item.with(kind: .toolRun(steps: steps, isExpanded: true, ending: ending, duration: duration))
        }
    }

    @concurrent
    private static func wanted(in items: [TranscriptItem], from directory: URL?) async -> [Wanted] {
        items.flatMap { item -> [Wanted] in
            guard case .toolRun(let steps, true, _, _) = item.kind else { return [] }

            return ToolStep.histories(in: steps).compactMap { index, history in
                steps[index].command.gitDirectory(from: directory).map { Wanted(item: item.id, index: index, history: history, directory: $0) }
            }
        }
    }
}
#endif
