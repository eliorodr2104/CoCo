import Foundation

/// Strategy used to pick among enabled CLIProxyAPI pool accounts for a request.
nonisolated enum CLIProxyRoutingStrategy: String, Sendable, Hashable, Codable, CaseIterable, Identifiable {
    case firstAvailable
    case roundRobin
    case sessionAffinity
    case fixed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstAvailable:  "First Available"
        case .roundRobin:      "Round Robin"
        case .sessionAffinity: "Session Affinity"
        case .fixed:           "Fixed Account"
        }
    }

    var detail: String {
        switch self {
        case .firstAvailable:
            "Uses the first healthy account in order and fails over if it hits quota or an error."
        case .roundRobin:
            "Rotates across healthy accounts for each request, continuing from the last account picked."
        case .sessionAffinity:
            "Keeps each chat on the same healthy account to preserve prompt caching, failing over when needed."
        case .fixed:
            "Pins requests to one chosen account without failing over to other accounts."
        }
    }

    /// Formats the routing strategy string reported by CLIProxyAPI itself (`round-robin`, `fill-first`, etc.).
    static func displayTitle(forServerStrategy raw: String?) -> String {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return "Unknown"
        }
        switch trimmed.lowercased() {
        case "round-robin", "roundrobin", "rr":
            return "Round Robin (server)"
        case "fill-first", "fillfirst", "ff":
            return "Fill First (server)"
        case "weighted-round-robin", "weightedroundrobin", "wrr":
            return "Weighted Round Robin (server)"
        default:
            return trimmed
        }
    }
}
