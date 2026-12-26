#if os(macOS)
import Foundation

/// What the account sheet is open for.
nonisolated struct CLIProxyAccountEdit: Identifiable, Equatable {

    /// Nil for a new one.
    let account: CLIProxyAccount?

    var id: String { account?.id ?? "new" }
}
#endif
