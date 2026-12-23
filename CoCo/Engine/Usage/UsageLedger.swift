import Foundation

/// Counts turns by day, provider and model, and keeps them in one small local JSON file.
actor UsageLedger {

    private let fileURL: URL?
    private let encoder = JSONEncoder()
    private var loaded : [UsageDay]?

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: "usage.json")) {
        self.fileURL = fileURL
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func days() -> [UsageDay] {
        if let loaded { return loaded }

        let stored = fileURL
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([UsageDay].self, from: $0) } ?? []
        loaded = stored
        return stored
    }

    func record(
        provider: ModelProvider,
        model   : String?,
        seconds : Double,
        failed  : Bool,
        usage   : TurnUsage?,
        at date : Date = .now
    ) throws(UsageError) {
        var all = days()
        let day = Self.day(of: date)
        let index = all.firstIndex {
            $0.day == day && $0.provider == provider.rawValue && $0.model == model
        }
        var entry = index.map { all[$0] } ?? UsageDay(day: day, provider: provider, model: model)
        entry.turns       += 1
        entry.failedTurns += failed ? 1 : 0
        entry.seconds     += max(0, seconds)
        if let usage {
            entry.add(usage)
        }
        if let index {
            all[index] = entry
        } else {
            all.append(entry)
        }
        try save(all)
    }

    /// Puts `days` in the place of every count there was, so reading the same sessions twice adds nothing.
    func replace(with days: [UsageDay]) throws(UsageError) {
        try save(days)
    }

    private func save(_ days: [UsageDay]) throws(UsageError) {
        // Kept in memory even when the disk refuses it: the next turn writes it again.
        loaded = days
        guard let fileURL else { return }

        do {
            try CoCoAppSupport.ensureParentDirectory(for: fileURL)
            try encoder.encode(days).write(to: fileURL, options: .atomic)
        } catch {
            throw .failed(error)
        }
    }

    /// Forgets every count and removes the file.
    func clear() throws(UsageError) {
        if let fileURL, FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                try FileManager.default.removeItem(at: fileURL)
            } catch {
                throw .failed(error)
            }
        }
        loaded = []
    }

    static func day(of date: Date, in timeZone: TimeZone = .current) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
    }
}
