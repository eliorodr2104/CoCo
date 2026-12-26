import Foundation

/// Load lifecycle state for CLIProxyAPI limits UI surfaces.
nonisolated enum CLIProxyLimitsLoadState: Sendable, Equatable {
    case idle
    case loading(previous: CLIProxyLimitsSnapshot?)
    case loaded(CLIProxyLimitsSnapshot)
    case failed(message: String, isAuthError: Bool, previous: CLIProxyLimitsSnapshot?)

    var snapshot: CLIProxyLimitsSnapshot? {
        switch self {
        case .idle:                        nil
        case .loading(let previous):       previous
        case .loaded(let snapshot):        snapshot
        case .failed(_, _, let previous):  previous
        }
    }

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    var isAuthError: Bool {
        switch self {
        case .failed(_, let isAuthError, _): isAuthError
        case .loaded(let snapshot):          snapshot.isAuthError
        case .idle, .loading:                false
        }
    }

    var errorMessage: String? {
        switch self {
        case .failed(let message, _, _): message
        case .loaded(let snapshot):      snapshot.error
        case .idle, .loading:            nil
        }
    }
}
