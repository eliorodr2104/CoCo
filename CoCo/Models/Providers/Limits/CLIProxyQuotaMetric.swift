import Foundation

/// A normalized provider-defined numeric quota summary metric reported by CLIProxyAPI.
nonisolated struct CLIProxyQuotaMetric: Sendable, Hashable, Identifiable {
    let key     : String
    let label   : String
    let value   : Double
    let unit    : String?
    let currency: String?

    var id: String { key }
}
