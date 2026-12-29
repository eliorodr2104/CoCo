#if os(macOS)
import Foundation

/// How a server, or one still being written, presents itself on its row.
nonisolated extension MCPServerDraft {

    var symbol: String {
        if endpoint.isEmpty { return "server.rack" }
        guard isRemote else { return "terminal" }
        return effectiveRemote == .sse ? "dot.radiowaves.left.and.right" : "network"
    }

    /// Says how the endpoint typed so far was understood.
    var kindText: String {
        if endpoint.isEmpty { return "Paste the line from the server's instructions." }
        return isRemote ? "Remote server (\(effectiveRemote.rawValue))" : "Runs on this Mac (stdio)"
    }
}
#endif
