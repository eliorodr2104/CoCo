#if os(macOS)
import Foundation

/// What came of connecting to an agent when the person asked for it.
nonisolated enum ProviderTest: Sendable, Equatable {

    case checking
    /// It answered, and somebody is signed in.
    case connected
    case signInRequired
    case failed(message: String)

    init(error: ProviderError) {
        switch error {
        case .signInRequired, .rpcError(ProviderError.authRequired, _): self = .signInRequired
        // Its own words. The protocol they came through says nothing to the person.
        case .rpcError(_, let message), .transportFailed(let message):  self = .failed(message: message)
        case .processNotRunning:                                        self = .failed(message: "It stopped before it answered.")
        case .timeout:                                                  self = .failed(message: "It did not answer in time.")
        case .executableNotFound(let name):                             self = .failed(message: "\(name) was not found on this Mac.")
        default:                                                        self = .failed(message: error.localizedDescription)
        }
    }
}
#endif
