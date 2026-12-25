#if os(macOS)
import Foundation

/// An event in plain words. The protocol's own names are in what opens under it, and in the report.
nonisolated extension ProviderDiagnosticEvent {

    var title: String {
        switch kind {
        case "initialize":                 return "Connection"
        case "session/new":                return "New session"
        case "session/prompt":             return "Message"
        case "session/cancel":             return "Stop"
        case "session/options":            return "Session options"
        case "session/request_permission": return "Permission request"
        case "eof":                        return "End of connection"
        case _ where kind.hasPrefix("unreadable line"): return "Unreadable reply"
        default:                           return Self.words(kind.split(separator: "/").last.map(String.init) ?? kind)
        }
    }

    var outcomeTitle: String {
        switch outcome {
        case "ok":               return "OK"
        case "asked":            return "Asked user"
        case "invalid_response": return "Unexpected reply"
        // The reason is in what opens under it.
        default:                 return Self.words(outcome.split(separator: ":").first.map(String.init) ?? outcome)
        }
    }

    var durationTitle: String {
        guard let durationMs else { return "—" }

        return durationMs < 1000 ? String(format: "%.0f ms", durationMs) : String(format: "%.1f s", durationMs / 1000)
    }

    /// `request_permission` is `Request permission`.
    private static func words(_ name: String) -> String {
        let words = name.replacingOccurrences(of: "_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}
#endif
