import Foundation

/// Why a CLIProxyAPI server gave no usable answer. Never holds the API key or what the server wrote.
nonisolated enum CLIProxyError: LocalizedError, Equatable {
    case unauthorized(status: Int, sentKey: Bool)
    case http(status: Int)
    case redirected
    case tooLarge
    case notAModelList
    case timedOut
    case unreachable(URLError.Code)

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
        }
    }
}
