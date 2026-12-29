import Foundation

/// Load lifecycle state for CLIProxyAPI limits UI surfaces.
nonisolated enum CLIProxyLimitsLoadState: Sendable, Equatable {
    case idle
    case loading(previous: CLIProxyLimitsSnapshot?)
    case loaded(CLIProxyLimitsSnapshot)
    /// `cause` is nil when the server was never asked, as the key could not be read.
    case failed(message: String, isAuthError: Bool, previous: CLIProxyLimitsSnapshot?, cause: CLIProxyError? = nil)

    var snapshot: CLIProxyLimitsSnapshot? {
        switch self {
        case .idle:                          nil
        case .loading(let previous):         previous
        case .loaded(let snapshot):          snapshot
        case .failed(_, _, let previous, _): previous
        }
    }

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    var isAuthError: Bool {
        switch self {
        case .failed(_, let isAuthError, _, _): isAuthError
        case .loaded(let snapshot):             snapshot.isAuthError
        case .idle, .loading:                   false
        }
    }

    var errorMessage: String? {
        switch self {
        case .failed(let message, _, _, _): message
        case .loaded(let snapshot):         snapshot.error
        case .idle, .loading:               nil
        }
    }

    var cause: CLIProxyError? {
        switch self {
        case .failed(_, _, _, let cause): cause
        case .loaded(let snapshot):       snapshot.cause
        case .idle, .loading:             nil
        }
    }
}
