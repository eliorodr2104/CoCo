import Foundation

/// The accounts of one provider behind CLIProxyAPI, as they are shown together.
nonisolated struct PoolGroup: Identifiable, Hashable, Sendable {

    let id      : String
    let title   : String
    /// Nil for one CoCo has no logo of.
    let provider: ModelProvider?
    /// None when no account tells what it has left.
    let windows : [PoolWindow]
    /// How each account stands, by the limit it reaches first.
    let accounts: [NeonSegment]

    /// The ones that are off are left out.
    static func groups(
        of accounts: [CLIProxyAccountLimits],
        at now     : Date = .now
    ) -> [PoolGroup] {
        let pools = CLIProxyPooledLimits.build(from: accounts, at: now)
        return CLIProxyPooledLimits.byProvider(accounts).map { key, members in
            let labels = NeonSegment.labels(for: members.map(\.displayName))
            return PoolGroup(
                id      : key,
                title   : CLIProxyPooledLimits.providerTitle(for: key),
                provider: CLIProxyPooledLimits.modelProvider(for: key),
                windows : (pools.first { $0.id == key }?.windows ?? []).map {
                    PoolWindow($0, accounts: members, labels: labels, at: now)
                },
                accounts: zip(members, labels).map { tightest(of: $0, label: $1, at: now) }
            )
        }
    }

    /// What is used up first is what stops an account. Limits of single models count only where there is no other.
    private static func tightest(
        of account: CLIProxyAccountLimits,
        label     : String,
        at now    : Date
    ) -> NeonSegment {
        let told   = account.windows.filter { $0.remainingFraction != nil }
        let shared = told.filter { CLIProxyPooledLimits.windowOrder.contains($0.kind) }
        let first  = (shared.isEmpty ? told : shared).min { ($0.remainingFraction ?? 1) < ($1.remainingFraction ?? 1) }
        return NeonSegment(
            account,
            label   : label,
            left    : first?.remainingFraction,
            resetsAt: first?.resetsAt,
            limit   : shared.isEmpty ? first?.label : nil,
            at      : now
        )
    }

    /// The limit that is reached first, told while the group is closed.
    var tightest: PoolWindow? {
        windows.min { $0.left < $1.left }
    }

    /// What all of them have left of it. Nil when nobody tells.
    private var left: Double? {
        let told = accounts.compactMap(\.left)
        return tightest?.left ?? (told.isEmpty ? nil : told.reduce(0, +) / Double(told.count))
    }

    /// All the accounts as one, for the bar of a closed group: nobody could tell whose its parts would be.
    var whole: NeonSegment {
        let conditions = Set(accounts.map(\.condition))
        let condition  = left.map { $0 > 0 ? .open : .spent } ?? (conditions.count == 1 ? conditions.first : nil) ?? .unknown
        return NeonSegment(id: id, name: title, condition: condition, left: left, words: words)
    }

    /// `34% left`, or why there is no figure.
    var summary: String {
        if let left { return "\(PoolWording.percent(left)) left" }

        let notes = Set(accounts.map(\.note))
        return notes.count == 1 ? notes.first ?? "" : "No quota data"
    }

    /// For VoiceOver and the tooltip of a closed group.
    var words: String {
        let count = accounts.count == 1 ? "1 account" : "\(accounts.count) accounts"
        return [tightest.map { "\($0.title) limit, \(summary)" } ?? summary, count].joined(separator: ", ")
    }

    /// How many can answer now.
    var health: Health {
        let open = accounts.count { $0.condition == .open }
        return open == accounts.count ? .good : open > 0 ? .mixed : accounts.allSatisfy { $0.condition == .unknown } ? .unknown : .out
    }

    enum Health: Hashable, Sendable {
        case good
        case mixed
        case out
        case unknown
    }
}
