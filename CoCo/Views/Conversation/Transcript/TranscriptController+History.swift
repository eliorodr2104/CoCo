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

    /// How long a box waits for its history before it opens without it.
    static let historyPatience = Duration.milliseconds(120)

    /// `items` with the commits its open Git steps are drawn with. They are read before the box is laid out, so
    /// it opens at its size, and once: a box that stays open keeps the history it was opened with. A repository slow
    /// to read does not hold the box, or the clicks after the one that opened it: its commits come in when they are read.
    func addingHistories(to items: [TranscriptItem]) async -> [TranscriptItem] {
        guard let gitHistory else { return items }

        let wanted  = await Self.wanted(in: items, from: workingDirectory?())
        guard !wanted.isEmpty else { return items }

        let missing = wanted.filter { step in
            let key = StepKey(item: step.item, index: step.index)
            return graphs[key] == nil && !readingHistories.contains(key)
        }
        // A chat with every box open goes through few folders.
        let directories     = Array(Set(missing.map(\.directory)).prefix(4))
        let (reads, reader) = AsyncStream.makeStream(of: Void.self)
        for directory in directories {
            let steps = missing.filter { $0.directory == directory }
            let keys  = Set(steps.map { StepKey(item: $0.item, index: $0.index) })
            readingHistories.formUnion(keys)
            Task {
                let history = await gitHistory(directory)
                readingHistories.subtract(keys)
                keep(history, for: steps)
                // The box is open already, and grows by what was read.
                if case .terminated = reader.yield() { showHistories(of: Set(steps.map(\.item))) }
            }
        }
        if !directories.isEmpty {
            let patience = Task {
                try? await Task.sleep(for: Self.historyPatience)
                reader.finish()
            }
            var left = directories.count
            for await _ in reads {
                left -= 1
                if left == 0 { break }
            }
            patience.cancel()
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

    private func keep(_ history: GitHistory?, for steps: [Wanted]) {
        for step in steps {
            let graph: GitGraph? = switch step.history {
            case .latest:             history?.graph
            case .listed(let hashes): history?.graph(of: hashes)
            }
            graphs.updateValue(graph, forKey: StepKey(item: step.item, index: step.index))
        }
    }

    private func showHistories(of items: Set<TranscriptItem.ID>) {
        for item in items {
            enqueue {
                guard let window = self.window else { return }
                await self.apply(window, mode: .expansion(item))
            }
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
