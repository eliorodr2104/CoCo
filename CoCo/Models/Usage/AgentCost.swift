import Foundation

/// What a session has cost since it began, as its agent reckons it. No bill.
nonisolated struct AgentCost: Sendable, Hashable {

    let amount  : Double
    /// A currency's code, or a unit such as `credits`.
    let currency: String

    /// Nil unless `amount` is one.
    init?(
        amount  : Double?,
        currency: String?
    ) {
        guard let amount, amount.isFinite, amount >= 0, let currency, !currency.isEmpty else { return nil }

        self.amount   = amount
        self.currency = currency
    }
}
