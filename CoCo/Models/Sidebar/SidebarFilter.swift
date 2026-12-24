import Foundation

/// Which chats are shown. Values of one group are alternatives, and every group that has any has to agree.
nonisolated struct SidebarFilter: Equatable, Sendable {

    enum Status: String, CaseIterable, Identifiable, Sendable {

        case working
        case waiting
        case unread
        case failed

        var id   : String { rawValue }
        var title: String { rawValue.capitalized }

        func matches(_ thread: SidebarThread) -> Bool {
            switch self {
                case .working: thread.status == .working
                case .waiting: thread.status == .waiting
                case .unread : thread.hasUnreadReply
                case .failed : thread.status == .error
            }
        }
    }

    /// Whole days, today included, as the dates in the rows are.
    enum Period: Int, CaseIterable, Identifiable, Sendable {

        case today = 1
        case week  = 7
        case month = 30

        var id: Int { rawValue }

        var title: String {
            switch self {
                case .today: "Today"
                case .week : "7 days"
                case .month: "30 days"
            }
        }

        var phrase: String {
            self == .today ? title : "Last \(title)"
        }

        func contains(
            _ date  : Date,
            now     : Date,
            calendar: Calendar = .current
        ) -> Bool {
            let today = calendar.startOfDay(for: now)
            return date >= calendar.date(byAdding: .day, value: 1 - rawValue, to: today) ?? today
        }
    }

    var statuses : Set<Status> = []
    var providers: Set<ModelProvider> = []
    var period   : Period?
    var query    = ""

    /// How many values are chosen. What is searched for is not one: it is in its field to be seen.
    var count: Int {
        statuses.count + providers.count + (period == nil ? 0 : 1)
    }

    /// What is searched for, without the space around it.
    var needle: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// It may leave something out.
    var isActive: Bool {
        count > 0 || !needle.isEmpty
    }

    func contains(_ value: SidebarFilterValue) -> Bool {
        switch value {
            case .status(let status)    : statuses.contains(status)
            case .provider(let provider): providers.contains(provider)
            case .period(let period)    : self.period == period
        }
    }

    /// The filter with `value`, or without it if it had it.
    func toggling(_ value: SidebarFilterValue) -> SidebarFilter {
        var next = self
        switch value {
            case .status(let status)    : next.statuses.formSymmetricDifference([status])
            case .provider(let provider): next.providers.formSymmetricDifference([provider])
            case .period(let period)    : next.period = self.period == period ? nil : period
        }
        return next
    }

    /// The name of a project finds all of its chats.
    func matches(
        _ thread  : SidebarThread,
        in project: String,
        now       : Date
    ) -> Bool {
        if !statuses.isEmpty, !statuses.contains(where: { $0.matches(thread) }) { return false }
        if !providers.isEmpty, thread.provider.map(providers.contains) != true { return false }
        if let period, !period.contains(thread.lastMessageAt, now: now) { return false }
        return finds(thread.title) || finds(project)
    }

    func finds(_ words: String) -> Bool {
        needle.isEmpty || words.localizedCaseInsensitiveContains(needle)
    }

    /// What it does, said as one would: `Waiting or Failed · Codex · Last 7 days`.
    var phrase: String {
        let groups = [
            Status.allCases.filter(statuses.contains).map(\.title),
            ModelProvider.allCases.filter(providers.contains).map(\.title),
            period.map { [$0.phrase] } ?? [],
        ]
        // The app speaks English, whatever the system does.
        let either = ListFormatStyle<StringStyle, [String]>.list(type: .or).locale(Locale(identifier: "en_US"))
        let said   = groups.filter { !$0.isEmpty }.map { $0.formatted(either) }
        return said.isEmpty ? "Every chat" : said.joined(separator: " · ")
    }
}
