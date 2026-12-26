import Foundation

/// Why a CLIProxyAPI server gave no usable answer. Never holds the API key or what the server wrote.
nonisolated enum CLIProxyError: LocalizedError, Equatable, Sendable {
    case unauthorized(status: Int, sentKey: Bool)
    case http(status: Int)
    case redirected
    case tooLarge
    case notAModelList
    case timedOut
    case unreachable(URLError.Code)
    case rateLimited(retryAfter: TimeInterval?)
    case quotaExhausted(resetsAt: Date?)
    case serviceUnavailable(status: Int, retryAfter: TimeInterval?)
    case invalidResponse
    case cancelled
    case noUsableAccount(summary: String)
    case managementUnavailable(status: Int?)

    var isRetryable: Bool {
        switch self {
        case .rateLimited, .serviceUnavailable, .timedOut:
            return true
        case .unreachable(let code):
            return code == .networkConnectionLost || code == .notConnectedToInternet || code == .timedOut
        case .http(let status):
            return status >= 500
        case .unauthorized, .quotaExhausted, .redirected, .tooLarge, .notAModelList,
             .invalidResponse, .cancelled, .noUsableAccount, .managementUnavailable:
            return false
        }
    }

    var shouldFailover: Bool {
        switch self {
        case .unauthorized, .rateLimited, .quotaExhausted, .serviceUnavailable, .timedOut, .unreachable:
            return true
        case .http(let status):
            return status >= 500 || status == 402
        case .redirected, .tooLarge, .notAModelList, .invalidResponse, .cancelled,
             .noUsableAccount, .managementUnavailable:
            return false
        }
    }

    func accountHealth(at now: Date = .now) -> CLIProxyAccountHealth? {
        switch self {
        case .unauthorized:
            return .authenticationFailure(reason: errorDescription)
        case .rateLimited(let retryAfter):
            return .rateLimited(retryAfter: retryAfter.map { now.addingTimeInterval(max(0, $0)) }, reason: errorDescription)
        case .quotaExhausted(let resetsAt):
            return .quotaExhausted(resetsAt: resetsAt, reason: errorDescription)
        case .serviceUnavailable(_, let retryAfter):
            return .temporarilyUnavailable(retryAfter: retryAfter.map { now.addingTimeInterval(max(0, $0)) }, reason: errorDescription)
        case .timedOut, .unreachable:
            return .temporarilyUnavailable(retryAfter: now.addingTimeInterval(30), reason: errorDescription)
        case .http(let status) where status >= 500:
            return .temporarilyUnavailable(retryAfter: now.addingTimeInterval(30), reason: errorDescription)
        case .http, .redirected, .tooLarge, .notAModelList, .invalidResponse, .cancelled,
             .noUsableAccount, .managementUnavailable:
            return nil
        }
    }

    func toProviderError(provider: ModelProvider) -> ProviderError {
        switch self {
        case .unauthorized:
            .signInRequired(provider)
        case .cancelled:
            .cancelled
        case .timedOut:
            .timeout(method: "chat/completions")
        case .noUsableAccount(let summary):
            .notReady(summary)
        default:
            .rpcError(code: ProviderError.toolFailure, message: errorDescription ?? "CLIProxyAPI request failed.")
        }
    }

    var errorDescription: String? {
        switch self {
            case .unauthorized(let status, true):  "The server refused the API key (HTTP \(status))."
            case .unauthorized(let status, false): "The server asks for an API key (HTTP \(status))."
            case .http(let status):                "The server answered with an error (HTTP \(status))."
            case .redirected:
                "The server sent CoCo to another address, which it does not follow. Enter the final address."
            case .tooLarge:                        "The answer is too large to be a list of models."
            case .notAModelList:                   "The server answered, but not with a list of models. Check the address."
            case .timedOut:                        "The server did not answer in time."
            case .unreachable(let code):           "The server cannot be reached (error \(code.rawValue)). Check that it is running."
            case .rateLimited(let retryAfter):
                if let retryAfter, retryAfter > 0 {
                    "The server is rate-limiting requests (retry after \(Int(retryAfter.rounded(.up)))s)."
                } else {
                    "The server is rate-limiting requests."
                }
            case .quotaExhausted(let resetsAt):
                if let resetsAt {
                    "The account quota is exhausted (resets \(resetsAt.formatted(date: .omitted, time: .shortened)))."
                } else {
                    "The account quota is exhausted."
                }
            case .serviceUnavailable(let status, let retryAfter):
                if let retryAfter, retryAfter > 0 {
                    "The server is temporarily unavailable (HTTP \(status), retry after \(Int(retryAfter.rounded(.up)))s)."
                } else {
                    "The server is temporarily unavailable (HTTP \(status))."
                }
            case .invalidResponse:                 "The server returned an invalid or unexpected response."
            case .cancelled:                       "The request was cancelled."
            case .noUsableAccount(let summary):    summary
            case .managementUnavailable(let status):
                if let status {
                    "The CLIProxyAPI management API is unavailable (HTTP \(status))."
                } else {
                    "The CLIProxyAPI management API is unavailable."
                }
        }
    }
}
