#if os(macOS)
import Foundation

extension TranscriptController {

    /// A step of a tool line.
    nonisolated struct StepKey: Sendable, Hashable {
        let item : TranscriptItem.ID
        let index: Int
    }

    /// A read under way for a step: where, and which one. It is dropped once its line is closed, its chat is left or
    /// the step wants another folder, and what comes of it then is let go.
    nonisolated struct HistoryRead: Sendable, Equatable {
        let directory : URL
        let generation: Int
    }

    private nonisolated struct Wanted: Sendable {
        let key      : StepKey
        let history  : ToolStep.History
        let directory: URL
    }

    /// How long a box waits for its history before it opens without it.
    static let historyPatience = Duration.milliseconds(120)

    /// `items` with the commits its open Git steps are drawn with. They are read before the box is laid out, so
    /// it opens at its size, and once: a box that stays open keeps the history it was opened with. A repository slow
    /// to read does not hold the box, or the clicks after the one that opened it: its commits come in when they are read.
    ///
    /// `generation` is the `historyGeneration` that `items` were made in. When it is over, they can have lines open
    /// that no longer are: nothing is read for them, as another application is on its way.
    func addingHistories(to items: [TranscriptItem], madeIn generation: Int) async -> [TranscriptItem] {
        guard let gitHistory else { return items }

        let wanted = await Self.wanted(in: items, from: workingDirectory?())
        var missing: [Wanted] = []
        if generation == historyGeneration {
            let directories  = Dictionary(wanted.map { ($0.key, $0.directory) }) { $1 }
            readingHistories = readingHistories.filter { directories[$0.key] == $0.value.directory }
            missing          = wanted.filter { graphs[$0.key] == nil && readingHistories[$0.key] == nil }
        }
        guard !wanted.isEmpty else { return items }

        // A chat with every box open goes through few folders.
        let directories     = Array(Set(missing.map(\.directory)).prefix(4))
        let (reads, reader) = AsyncStream.makeStream(of: Void.self)
        if !directories.isEmpty { historyGeneration += 1 }
        for directory in directories {
            let steps = missing.filter { $0.directory == directory }
            let read  = HistoryRead(directory: directory, generation: historyGeneration)
            for step in steps { readingHistories[step.key] = read }
            Task {
                let history = await gitHistory(directory)
                let waiting = steps.filter { readingHistories[$0.key] == read }
                keep(history, for: waiting)
                // The boxes are open already, and grow by what was read.
                if case .terminated = reader.yield() {
                    showHistories(of: Set(waiting.filter { (graphs[$0.key] ?? nil) != nil }.map(\.key.item)))
                }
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
        let shown = Set(wanted.map(\.key))
        return items.map { item in
            guard case .toolRun(var steps, true, let ending, let duration) = item.kind else { return item }

            for index in steps.indices where shown.contains(StepKey(item: item.id, index: index)) {
                steps[index].graph = graphs[StepKey(item: item.id, index: index)] ?? nil
            }
            return item.with(kind: .toolRun(steps: steps, isExpanded: true, ending: ending, duration: duration))
        }
    }

    /// Opened again, a box has the history of that moment. Without an `item`, none is open any more.
    func forgetHistories(of item: TranscriptItem.ID? = nil) {
        historyGeneration += 1
        graphs             = graphs.filter { item != nil && $0.key.item != item }
        readingHistories   = readingHistories.filter { item != nil && $0.key.item != item }
    }

    private func keep(_ history: GitHistory?, for steps: [Wanted]) {
        for step in steps {
            let graph: GitGraph? = switch step.history {
            case .latest:             history?.graph
            case .listed(let hashes): history?.graph(of: hashes)
            }
            graphs.updateValue(graph, forKey: step.key)
            readingHistories[step.key] = nil
        }
    }

    /// All in one application. One line opens as if clicked, and more are placed at once, with nothing to slide from.
    private func showHistories(of items: Set<TranscriptItem.ID>) {
        guard let item = items.first else { return }

        enqueue {
            guard let window = self.window else { return }
            await self.apply(window, mode: items.count == 1 ? .expansion(item) : .relayout)
        }
    }

    @concurrent
    private static func wanted(in items: [TranscriptItem], from directory: URL?) async -> [Wanted] {
        items.flatMap { item -> [Wanted] in
            guard case .toolRun(let steps, true, _, _) = item.kind else { return [] }

            return ToolStep.histories(in: steps).compactMap { index, history in
                steps[index].command.gitDirectory(from: directory).map {
                    Wanted(key: StepKey(item: item.id, index: index), history: history, directory: $0)
                }
            }
        }
    }
}
#endif
