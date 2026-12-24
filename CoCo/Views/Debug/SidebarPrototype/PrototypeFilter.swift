#if DEBUG && os(macOS)
import Foundation

/// Which chats are shown. Values of one group are alternatives, and every group that has any has to agree.
nonisolated struct PrototypeFilter: Equatable, Sendable {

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
    }

    static let providers: [ModelProvider] = [.claudeCode, .codex, .gemini, .mistral]

    var statuses : Set<Status> = []
    var providers: Set<ModelProvider> = []
    var period   : Period?
    var query    = ""

    /// How many values are chosen. What is searched for is not one: it is in its field to be seen.
    var count: Int {
        statuses.count + providers.count + (period == nil ? 0 : 1)
    }

    func contains(_ value: PrototypeFilterValue) -> Bool {
        switch value {
            case .status(let status)    : statuses.contains(status)
            case .provider(let provider): providers.contains(provider)
            case .period(let period)    : self.period == period
        }
    }

    /// The filter with `value`, or without it if it had it.
    func toggling(_ value: PrototypeFilterValue) -> PrototypeFilter {
        var next = self
        switch value {
            case .status(let status)    : next.statuses.formSymmetricDifference([status])
            case .provider(let provider): next.providers.formSymmetricDifference([provider])
            case .period(let period)    : next.period = self.period == period ? nil : period
        }
        return next
    }

    func matches(
        _ chat: PrototypeChat,
        now   : Date
    ) -> Bool {
        if !statuses.isEmpty, !statuses.contains(where: { $0.matches(chat.thread) }) { return false }
        if !providers.isEmpty, !providers.contains(chat.provider) { return false }
        if let period, now.timeIntervalSince(chat.thread.lastMessageAt) > Double(period.rawValue) * 86_400 { return false }
        return query.isEmpty || chat.thread.title.localizedCaseInsensitiveContains(query)
    }

    /// What it does, said as one would: `Waiting or Failed · Codex · Last 7 days`.
    var phrase: String {
        let groups = [
            Status.allCases.filter(statuses.contains).map(\.title),
            Self.providers.filter(providers.contains).map(\.title),
            period.map { [$0.phrase] } ?? [],
        ]
        // The app speaks English, whatever the system does.
        let either = ListFormatStyle<StringStyle, [String]>.list(type: .or).locale(Locale(identifier: "en_US"))
        let said   = groups.filter { !$0.isEmpty }.map { $0.formatted(either) }
        return said.isEmpty ? "Every chat" : said.joined(separator: " · ")
    }
}
#endif
