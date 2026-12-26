#if os(macOS)
import Foundation

/// What is known of the models of a server, in words.
nonisolated enum APIProfileStatus {

    private static let shownModels = 6

    static func words(
        for state    : CLIProxyConnectionState,
        configuration: CLIProxyConfiguration
    ) -> String {
        switch state {
        case .unconfigured:          "Save the base URL first."
        case .disabled:              "Turn on “\(SettingsItem.proxyServer.title)” to test it."
        case .notTested:
            if let models = configuration.modelIDs, !models.isEmpty {
                "\(count(models.count)) at the last test"
            } else {
                "Not tested yet."
            }
        case .checking:              "Asking for its models…"
        case .connected(let models): models.isEmpty ? "Connected, no models" : "Connected, \(count(models.count))"
        case .failed(let message):   plain(message)
        }
    }

    /// All that was said of a failure, when the words leave a code out.
    static func detail(for state: CLIProxyConnectionState) -> String? {
        guard case .failed(let message) = state, plain(message) != message else { return nil }

        return message
    }

    /// How a test went. What else there is to settle is said where it is settled.
    static func badge(for state: CLIProxyConnectionState) -> ProviderBadge {
        switch state {
        case .checking:                            .checking
        case .connected:                           .connected
        case .failed:                              .failed
        case .unconfigured, .disabled, .notTested: .on
        }
    }

    /// Those it answers with now, or gave when it was last tested.
    static func models(
        for state    : CLIProxyConnectionState,
        configuration: CLIProxyConfiguration
    ) -> [CLIProxyModel] {
        if case .connected(let models) = state { return models }

        return (configuration.modelIDs ?? []).map(CLIProxyModel.init)
    }

    /// The first few names, and how many more there are.
    static func preview(of models: [CLIProxyModel]) -> String {
        let names = models.prefix(shownModels).map(\.info.title).joined(separator: ", ")
        let rest  = models.count - shownModels
        return rest > 0 ? "\(names) and \(rest) more" : names
    }

    /// `message` without the code in brackets, which only helps whoever looks into it.
    private static func plain(_ message: String) -> String {
        message.replacing(/\ \((?:HTTP|error) [^)]*\)/, with: "")
    }

    private static func count(_ models: Int) -> String {
        models == 1 ? "1 model" : "\(models) models"
    }
}
#endif
