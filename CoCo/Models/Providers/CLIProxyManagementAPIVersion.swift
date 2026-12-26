import Foundation

/// Supported CLIProxyAPI management API versions (`v8` preferred, `v0` fallback).
nonisolated enum CLIProxyManagementAPIVersion: String, Sendable, Hashable, Codable, CaseIterable {
    case v8
    case v0

    var basePath: String {
        switch self {
        case .v8: "v8/management"
        case .v0: "v0/management"
        }
    }

    var credentialsPath: String {
        switch self {
        case .v8: "credentials"
        case .v0: "auth-files"
        }
    }

    var credentialModelsPath: String {
        switch self {
        case .v8: "credentials/models"
        case .v0: "auth-files/models"
        }
    }

    var apiCallPath: String {
        switch self {
        case .v8: "requests/api-call"
        case .v0: "api-call"
        }
    }

    var cooldownResetPath: String {
        switch self {
        case .v8: "routing/cooldown/reset"
        case .v0: "reset-quota"
        }
    }

    /// `v8` serves plugin quota at `plugins/<id>/quota`; `v0` also exposes `quota/fetch`.
    func quotaFetchPath(pluginID: String?) -> String? {
        switch self {
        case .v8:
            guard let pluginID = pluginID?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !pluginID.isEmpty else { return nil }
            return "plugins/\(pluginID)/quota"
        case .v0:
            if let pluginID = pluginID?.trimmingCharacters(in: .whitespacesAndNewlines),
               !pluginID.isEmpty {
                return "plugins/\(pluginID)/quota"
            }
            return "quota/fetch"
        }
    }

    /// `routing/strategy` exists directly on `v0`; `v8` exposes config under `/config`.
    var routingStrategyPath: String? {
        switch self {
        case .v8: nil
        case .v0: "routing/strategy"
        }
    }
}
