import Foundation

/// Where a session begins. The ID is the agent's own, as `remoteSessionID(for:)` told it.
nonisolated enum SessionOrigin: Sendable, Hashable {

    case new
    case resume(String)
    case fork(String)
}
