import Foundation

/// How what is left of a limit is said.
nonisolated enum PoolWording {

    /// `68%`, and never `0%` for a little.
    static func percent(_ left: Double) -> String {
        let left = min(max(left, 0), 1)
        return left > 0 && left < 0.01 ? "<1%" : left.formatted(.percent.precision(.fractionLength(0)))
    }

    /// `resets in 2h 24m`; nil once that is past.
    static func reset(
        _ date: Date?,
        at now: Date
    ) -> String? {
        guard let date, date > now else { return nil }
        return "resets in \(CLIProxyPooledLimits.compactCountdown(until: date, from: now))"
    }

    /// `68% left, resets in 2h 24m`.
    static func left(
        _ left  : Double,
        resetsAt: Date?,
        at now  : Date
    ) -> String {
        ["\(percent(left)) left", reset(resetsAt, at: now)].compactMap(\.self).joined(separator: ", ")
    }

    /// `68% · 2h 24m`, where there is little room.
    static func short(
        _ left  : Double,
        resetsAt: Date?,
        at now  : Date
    ) -> String {
        guard let resetsAt, resetsAt > now else { return percent(left) }
        return "\(percent(left)) · \(CLIProxyPooledLimits.compactCountdown(until: resetsAt, from: now))"
    }

    /// `just now`, `4m ago`.
    static func age(
        of date: Date,
        at now : Date
    ) -> String {
        now.timeIntervalSince(date) < 60 ? "just now" : "\(CLIProxyPooledLimits.compactCountdown(until: now, from: date)) ago"
    }
}
