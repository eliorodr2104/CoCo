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
        default:                                                        self = .failed(message: error.localizedDescription)
        }
    }
}
#endif
