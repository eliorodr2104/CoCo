import Foundation

/// What the accounts of each provider have left together, per rolling window (session, daily, weekly, monthly).
/// Accounts keep the same order in every window.
nonisolated enum CLIProxyPooledLimits {

    struct ProviderGroup: Sendable, Hashable, Identifiable {
        let id           : String
        let providerKey  : String
        let title        : String
        let modelProvider: ModelProvider?
        let windows      : [WindowPool]
    }

    struct WindowPool: Sendable, Hashable, Identifiable {
        let id                       : String
        let kind                     : CLIProxyQuotaWindow.WindowKind
        let title                    : String
        let remainingFraction        : Double
        let usedFraction             : Double
        /// Pooled capacity fraction (`0...1`) restored when the soonest non-full account(s) reset.
        let nextRecoveryDeltaFraction: Double?
        let nextRecoveryAt           : Date?
        let slots                    : [AccountSlot]
    }

    struct AccountSlot: Sendable, Hashable, Identifiable {
        let id               : String
        let accountID        : String
        let displayName      : String
        let email            : String?
        let initials         : String
        let plan             : String?
        let health           : CLIProxyAccountHealth
        let remainingFraction: Double
        let usedFraction     : Double
        let resetsAt         : Date?
        let colorIndex       : Int
        let isStaleReading   : Bool
    }

    private static let providerOrder: [String] = [
        "codex", "claude", "xai", "antigravity", "gemini", "gemini-cli", "kimi",
    ]

    /// The rolling limits accounts have in common, and not those of one model.
    static let windowOrder: [CLIProxyQuotaWindow.WindowKind] = [
        .fiveHour, .daily, .weekly, .monthly,
    ]

    static func build(
        from accounts: [CLIProxyAccountLimits],
        at now       : Date = .now
    ) -> [ProviderGroup] {
        var result: [ProviderGroup] = []
        for (key, members) in byProvider(accounts) {
            var windows: [WindowPool] = []

            for kind in windowOrder {
                var slots: [AccountSlot] = []
                for account in members {
                    guard let window = account.windows.first(where: { $0.kind == kind && $0.remainingFraction != nil }),
                          let remainingRaw = window.remainingFraction else {
                        continue
                    }
                    let remaining = max(0, min(1, remainingRaw))
                    let used = max(0, min(1, 1 - remaining))
                    slots.append(AccountSlot(
                        id               : "\(account.id):\(kind.rawValue)",
                        accountID        : account.id,
                        displayName      : account.displayName,
                        email            : account.email,
                        initials         : initials(from: account.displayName, email: account.email),
                        plan             : account.plan,
                        health           : account.health,
                        remainingFraction: remaining,
                        usedFraction     : used,
                        resetsAt         : window.resetsAt,
                        colorIndex       : deterministicColorIndex(for: account.id),
                        isStaleReading   : account.isStaleReading
                    ))
                }
                guard !slots.isEmpty else { continue }

                let count = Double(slots.count)
                let pooledRemaining = max(0, min(1, slots.reduce(0) { $0 + $1.remainingFraction } / count))
                let pooledUsed = max(0, min(1, 1 - pooledRemaining))

                let recoveryCandidates = slots.compactMap { slot -> (slot: AccountSlot, reset: Date)? in
                    guard slot.remainingFraction < 0.9999,
                          let reset = slot.resetsAt,
                          reset > now else {
                        return nil
                    }
                    return (slot: slot, reset: reset)
                }

                let nextRecoveryAt: Date?
                let nextRecoveryDelta: Double?
                if let earliest = recoveryCandidates.map(\.reset).min() {
                    let batch = recoveryCandidates.filter { abs($0.reset.timeIntervalSince(earliest)) <= 60 }
                    let sumRecovered = batch.reduce(0.0) { $0 + max(0, 1 - $1.slot.remainingFraction) }
                    let delta = sumRecovered / count
                    if delta > 0 {
                        nextRecoveryAt = earliest
                        nextRecoveryDelta = min(1, delta)
                    } else {
                        nextRecoveryAt = nil
                        nextRecoveryDelta = nil
                    }
                } else {
                    nextRecoveryAt = nil
                    nextRecoveryDelta = nil
                }

                windows.append(WindowPool(
                    id                       : "\(key):\(kind.rawValue)",
                    kind                     : kind,
                    title                    : windowTitle(for: kind),
                    remainingFraction        : pooledRemaining,
                    usedFraction             : pooledUsed,
                    nextRecoveryDeltaFraction: nextRecoveryDelta,
                    nextRecoveryAt           : nextRecoveryAt,
                    slots                    : slots
                ))
            }

            guard !windows.isEmpty else { continue }
            result.append(ProviderGroup(
                id           : key,
                providerKey  : key,
                title        : providerTitle(for: key),
                modelProvider: modelProvider(for: key),
                windows      : windows
            ))
        }
        return result
    }

    /// The accounts that are on, by the provider they are of, in the order providers are told in.
    static func byProvider(_ accounts: [CLIProxyAccountLimits]) -> [(key: String, members: [CLIProxyAccountLimits])] {
        let active  = accounts.filter { $0.health.category != .disabled }
        let grouped = Dictionary(grouping: active) { account in
            let key = account.providerKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return key.isEmpty ? "unknown" : key
        }
        return grouped
            .map { (key: $0.key, members: $0.value) }
            .sorted { lhs, rhs in
                let li = providerOrder.firstIndex(of: lhs.key) ?? Int.max
                let ri = providerOrder.firstIndex(of: rhs.key) ?? Int.max
                if li != ri { return li < ri }
                return lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
            }
    }

    static func initials(from displayName: String, email: String?) -> String {
        let preferred: String = {
            if let email = email?.trimmingCharacters(in: .whitespacesAndNewlines), !email.isEmpty {
                let local = email.split(separator: "@", maxSplits: 1).first.map(String.init) ?? email
                if !local.isEmpty { return local }
            }
            return displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        }()

        let separators = CharacterSet(charactersIn: "._- ").union(.whitespacesAndNewlines)
        let parts = preferred
            .components(separatedBy: separators)
            .map { $0.filter { $0.isLetter || $0.isNumber } }
            .filter { !$0.isEmpty }

        if parts.count >= 2, let first = parts[0].first, let second = parts[1].first {
            return (String(first) + String(second)).uppercased()
        }
        if let single = parts.first, !single.isEmpty {
            return String(single.prefix(2)).uppercased()
        }
        let fallback = displayName.filter { $0.isLetter || $0.isNumber }
        return fallback.isEmpty ? "??" : String(fallback.prefix(2)).uppercased()
    }

    static func compactCountdown(until date: Date, from now: Date) -> String {
        let totalSeconds = max(0, Int(date.timeIntervalSince(now).rounded(.down)))
        if totalSeconds < 60 {
            return "<1m"
        }
        let days = totalSeconds / 86_400
        let hours = (totalSeconds % 86_400) / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        if days > 0 {
            return hours > 0 ? "\(days)d \(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        return "\(minutes)m"
    }

    /// Deterministic 64-bit FNV-1a hash so account avatar colors stay stable across launches.
    static func deterministicColorIndex(for id: String, paletteCount: Int = 6) -> Int {
        guard paletteCount > 0 else { return 0 }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let prime: UInt64 = 0x0000_0100_0000_01b3
        for byte in id.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return Int(hash % UInt64(paletteCount))
    }

    static func windowTitle(for kind: CLIProxyQuotaWindow.WindowKind) -> String {
        switch kind {
        case .fiveHour: "Session"
        case .daily:    "Daily"
        case .weekly:   "Weekly"
        case .monthly:  "Monthly"
        case .perModel: "Model"
        case .other:    "Limit"
        }
    }

    static func providerTitle(for key: String) -> String {
        switch key {
        case "codex":                "Codex"
        case "claude":               "Claude"
        case "xai":                  "Grok"
        case "antigravity":          "Antigravity"
        case "gemini", "gemini-cli": "Gemini"
        case "kimi":                 "Kimi"
        default:                     key.capitalized
        }
    }

    static func modelProvider(for key: String) -> ModelProvider? {
        switch key {
        case "codex":                .codex
        case "claude":               .claudeCode
        case "antigravity":          .antigravity
        case "gemini", "gemini-cli": .gemini
        case "kimi":                 .kimi
        default:                     nil
        }
    }
}
