import Foundation

/// How much of a plan's allowance is used, as the provider last said. Kept in memory only.
nonisolated struct ProviderLimits: Sendable, Hashable {

    struct Window: Sendable, Hashable {
        let minutes : Int
        /// From `0` to `1`; a provider may go past `1` when it allows overage.
        let used    : Double
        let resetsAt: Date?
    }

    /// Shortest first.
    let windows: [Window]
    let readAt : Date

    private init?(windows: [Window], readAt: Date) {
        guard !windows.isEmpty else { return nil }

        self.windows = windows.sorted { $0.minutes < $1.minutes }
        self.readAt  = readAt
    }

    /// Without the windows that have started again since, of which nothing is known. Nil when none is left.
    func current(at now: Date = .now) -> ProviderLimits? {
        ProviderLimits(windows: windows.filter { ($0.resetsAt ?? .distantFuture) > now }, readAt: readAt)
    }

    /// All that is known from both, the newest of each window: a provider may tell only the one that changed.
    func merged(with other: ProviderLimits?) -> ProviderLimits {
        guard let other else { return self }

        let (newer, older) = readAt >= other.readAt ? (self, other) : (other, self)
        let windows = newer.windows + older.windows.filter { old in !newer.windows.contains { $0.minutes == old.minutes } }
        return ProviderLimits(windows: windows, readAt: newer.readAt) ?? newer
    }

    /// Reads Claude Code's `rate_limit_event`.
    init?(claudeEvent json: JSONValue, readAt: Date = .now) {
        let windows = json["rate_limit_info"]?["unifiedWindows"]
        self.init(
            windows: [("five_hour", 300), ("seven_day", 10_080)].compactMap { key, minutes in
                guard let used = windows?[key]?["utilization"]?.doubleValue else { return nil }

                return Window(
                    minutes : minutes,
                    used    : used,
                    resetsAt: Self.date(windows?[key]?["resetsAt"])
                )
            },
            readAt: readAt
        )
    }

    /// Reads the result of Codex's `account/rateLimits/read`, or its `account/rateLimits/updated`. The account it names is left out.
    init?(codexResult json: JSONValue, readAt: Date = .now) {
        let limits = json["rateLimits"]
        // Some models have an allowance of their own, which is not the plan's.
        if let id = limits?["limitId"]?.stringValue, id != "codex" { return nil }
        self.init(
            windows: ["primary", "secondary"].compactMap { key in
                guard let window  = limits?[key],
                      let percent = window["usedPercent"]?.doubleValue,
                      let minutes = window["windowDurationMins"]?.intValue else { return nil }

                return Window(
                    minutes : minutes,
                    used    : percent / 100,
                    resetsAt: Self.date(window["resetsAt"])
                )
            },
            readAt: readAt
        )
    }

    private static func date(_ value: JSONValue?) -> Date? {
        value?.doubleValue.map(Date.init(timeIntervalSince1970:))
    }
}
