import Foundation

/// Talks to a CLIProxyAPI server through its OpenAI-compatible API. Holds no key and no address:
/// whoever calls gives both, the key only when it was saved for that very endpoint.
nonisolated struct CLIProxyClient: Sendable {

    /// Far more than any list of models, far less than what would hurt.
    static let maximumAnswerSize = 2 * 1024 * 1024

    let session         : URLSession
    let streamingSession: URLSession

    init(
        session         : URLSession = CLIProxyClient.makeSession(),
        streamingSession: URLSession? = nil
    ) {
        self.session          = session
        self.streamingSession = streamingSession ?? session
    }

    /// Nothing is kept on disk, and a server that answers drop by drop is cut off too.
    static func makeSession(
        timeout        : TimeInterval = 10,
        protocolClasses: [AnyClass]? = nil
    ) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest  = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.urlCache               = nil
        configuration.urlCredentialStorage   = nil
        configuration.httpCookieStorage      = nil
        configuration.httpShouldSetCookies   = false
        if let protocolClasses {
            configuration.protocolClasses = protocolClasses
        }
        return URLSession(configuration: configuration)
    }

    /// Ephemeral session suited for long-lived SSE streams: idle chunks time out after `requestTimeout`,
    /// while the whole-response cap allows extended generations.
    static func makeStreamingSession(
        requestTimeout : TimeInterval = 120,
        protocolClasses: [AnyClass]? = nil
    ) -> URLSession {
        let bounded = min(max(requestTimeout, 1), 600)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest  = bounded
        configuration.timeoutIntervalForResource = max(bounded * 4, 600)
        configuration.urlCache               = nil
        configuration.urlCredentialStorage   = nil
        configuration.httpCookieStorage      = nil
        configuration.httpShouldSetCookies   = false
        if let protocolClasses {
            configuration.protocolClasses = protocolClasses
        }
        return URLSession(configuration: configuration)
    }

    /// `GET /v1/models`.
    @concurrent
    func models(
        at endpoint: CLIProxyEndpoint,
        key        : String?
    ) async throws(CLIProxyError) -> [CLIProxyModel] {
        let data: Data
        do {
            data = try await answer(to: Self.request("models", at: endpoint, key: key), sentKey: key != nil)
        } catch let error as CLIProxyError {
            throw error
        } catch let error as URLError where error.code == .timedOut {
            throw .timedOut
        } catch {
            throw .unreachable((error as? URLError)?.code ?? .unknown)
        }
        guard let models = CLIProxyModel.list(from: data) else { throw .notAModelList }
        return models
    }

    /// Any call to the server starts here. Chat (`chat/completions`, M5) needs its body, `POST` and a session
    /// without the whole-answer time limit of `makeSession`, which would cut a long reply.
    static func request(
        _ call     : String,
        at endpoint: CLIProxyEndpoint,
        key        : String?
    ) -> URLRequest {
        var request = URLRequest(url: endpoint.url(for: call), cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let key {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func answer(to request: URLRequest, sentKey: Bool) async throws -> Data {
        let (bytes, response) = try await session.bytes(for: request, delegate: RedirectRefusal())
        // What is left unread, after an error or past the limit, is not downloaded.
        defer { bytes.task.cancel() }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
            case 200..<300: break
            case 300..<400: throw CLIProxyError.redirected
            case 401, 403:  throw CLIProxyError.unauthorized(status: status, sentKey: sentKey)
            default:        throw CLIProxyError.http(status: status)
        }
        guard response.expectedContentLength <= Self.maximumAnswerSize else { throw CLIProxyError.tooLarge }

        var data = Data()
        for try await byte in bytes {
            guard data.count < Self.maximumAnswerSize else { throw CLIProxyError.tooLarge }
            data.append(byte)
        }
        return data
    }
}
