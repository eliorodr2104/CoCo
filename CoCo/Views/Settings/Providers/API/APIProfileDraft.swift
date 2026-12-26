#if os(macOS)
import Foundation

/// The address of a server as it is typed, against the one that is saved. It asks nothing of anyone.
nonisolated struct APIProfileDraft: Sendable, Equatable {

    var address = ""

    init() {}

    /// A profile without an address starts from the usual one of its kind, which is only used once it is saved.
    init(
        of kind      : APIProfileKind,
        configuration: CLIProxyConfiguration
    ) {
        address = configuration.baseURLString.isEmpty ? kind.suggestedBaseURL : configuration.baseURLString
    }

    private var trimmed: String {
        address.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Nil while it is not one that can be used.
    var endpoint: CLIProxyEndpoint? {
        try? CLIProxyEndpoint(trimmed)
    }

    /// What is wrong with it. An empty one is no mistake: saved, it means none.
    var problem: CLIProxyEndpoint.Problem? {
        guard !trimmed.isEmpty else { return nil }
        do {
            _ = try CLIProxyEndpoint(trimmed)
            return nil
        } catch {
            return error
        }
    }

    func isChanged(from configuration: CLIProxyConfiguration) -> Bool {
        trimmed != configuration.baseURLString
    }

    func canBeSaved(over configuration: CLIProxyConfiguration) -> Bool {
        isChanged(from: configuration) && problem == nil
    }

    /// A key is kept for one server, so which one has to be settled first.
    func allowsKey(for configuration: CLIProxyConfiguration) -> Bool {
        configuration.endpoint != nil && !isChanged(from: configuration)
    }

    func allowsTest(
        of configuration: CLIProxyConfiguration,
        isBusy          : Bool
    ) -> Bool {
        configuration.isInUse && !isChanged(from: configuration) && !isBusy
    }
}
#endif
