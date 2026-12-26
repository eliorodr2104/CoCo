import Foundation

/// Chat completions (streaming and non-streaming), health checks, and structured error mapping
/// for OpenAI-compatible CLIProxyAPI endpoints.
nonisolated extension CLIProxyClient {

    /// Maximum error body bytes inspected when classifying quota vs rate-limit errors.
    static let maximumErrorBodySize = 32 * 1024

    struct ChatRequest: Sendable {
        let model           : String
        let messages        : [JSONValue]
        let stream          : Bool
        let sessionID       : String?
        let reasoningEffort : ReasoningEffort?
        let timeoutSeconds  : TimeInterval?

        init(
            model          : String,
            messages       : [JSONValue],
            stream         : Bool,
            sessionID      : String? = nil,
            reasoningEffort: ReasoningEffort? = nil,
            timeoutSeconds : TimeInterval? = nil
        ) {
            self.model           = model
            self.messages        = messages
            self.stream          = stream
            self.sessionID       = sessionID
            self.reasoningEffort = reasoningEffort
            self.timeoutSeconds  = timeoutSeconds
        }
    }

    /// Checks `/healthz` liveness and `/v1/models` availability, measuring round-trip latency without leaking secrets.
    @concurrent
    func healthCheck(
        at endpoint: CLIProxyEndpoint,
        key        : String?
    ) async -> CLIProxyHealthReport {
        let checkedAt = Date.now
        let clock = ContinuousClock()
        let start = clock.now

        var healthzReachable = false
        var healthRequest = URLRequest(url: endpoint.healthURL(), cachePolicy: .reloadIgnoringLocalCacheData)
        healthRequest.httpMethod = "GET"
        healthRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        if let (_, response) = try? await session.data(for: healthRequest, delegate: RedirectRefusal()),
           let http = response as? HTTPURLResponse,
           (200..<300).contains(http.statusCode) {
            healthzReachable = true
        }

        let modelsCount: Int?
        let errorMessage: String?
        do {
            let discovered = try await models(at: endpoint, key: key)
            modelsCount = discovered.count
            errorMessage = nil
        } catch {
            modelsCount = nil
            errorMessage = error.localizedDescription
        }

        let elapsed = start.duration(to: clock.now)
        let latencyMs = Int(elapsed.components.seconds * 1_000) + Int(elapsed.components.attoseconds / 1_000_000_000_000_000)

        return CLIProxyHealthReport(
            isHealthy            : modelsCount != nil,
            healthzReachable     : healthzReachable,
            modelsCount          : modelsCount,
            latencyMs            : max(0, latencyMs),
            managementAPIVersion : nil,
            serverRoutingStrategy: nil,
            checkedAt            : checkedAt,
            errorMessage         : errorMessage
        )
    }

    /// Executes a non-streaming `POST /v1/chat/completions`.
    @concurrent
    func completeChat(
        _ payload  : ChatRequest,
        at endpoint: CLIProxyEndpoint,
        key        : String?
    ) async throws(CLIProxyError) -> CLIProxySSEParser.NonStreamingResponse {
        let request = Self.chatURLRequest(payload, stream: false, at: endpoint, key: key)
        let data: Data
        do {
            data = try await fetchChatBody(for: request, sentKey: key != nil)
        } catch let error as CLIProxyError {
            throw error
        } catch is CancellationError {
            throw .cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw .cancelled
        } catch let error as URLError where error.code == .timedOut {
            throw .timedOut
        } catch {
            throw .unreachable((error as? URLError)?.code ?? .unknown)
        }
        return try CLIProxySSEParser.parseNonStreamingResponse(from: data)
    }

    /// Executes a streaming SSE `POST /v1/chat/completions`, forwarding incremental events to `onEvent`.
    @concurrent
    func streamChat(
        _ payload  : ChatRequest,
        at endpoint: CLIProxyEndpoint,
        key        : String?,
        onEvent    : @Sendable (CLIProxySSEParser.Event) async -> Void
    ) async throws(CLIProxyError) {
        let request = Self.chatURLRequest(payload, stream: true, at: endpoint, key: key)
        var parser = CLIProxySSEParser()
        var chunkBuffer = Data()
        var sawDone = false

        do {
            let (bytes, response) = try await streamingSession.bytes(for: request, delegate: RedirectRefusal())
            defer { bytes.task.cancel() }

            guard let http = response as? HTTPURLResponse else {
                throw CLIProxyError.invalidResponse
            }
            guard (200..<300).contains(http.statusCode) else {
                let errorBody = try await readBoundedErrorBody(bytes)
                throw Self.classifyHTTPFailure(
                    status : http.statusCode,
                    headers: http.allHeaderFields,
                    body   : errorBody,
                    sentKey: key != nil
                )
            }

            for try await byte in bytes {
                try Task.checkCancellation()
                chunkBuffer.append(byte)
                if byte == 0x0A || chunkBuffer.count >= 1024 {
                    let events = parser.push(chunkBuffer)
                    chunkBuffer.removeAll(keepingCapacity: true)
                    for event in events {
                        if case .done = event {
                            sawDone = true
                            await onEvent(event)
                            return
                        }
                        await onEvent(event)
                    }
                }
            }

            if !chunkBuffer.isEmpty {
                let events = parser.push(chunkBuffer)
                for event in events {
                    if case .done = event { sawDone = true }
                    await onEvent(event)
                }
            }
            if !sawDone {
                for event in parser.finish() {
                    await onEvent(event)
                }
            }
        } catch let error as CLIProxyError {
            throw error
        } catch is CancellationError {
            throw .cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw .cancelled
        } catch let error as URLError where error.code == .timedOut {
            throw .timedOut
        } catch {
            throw .unreachable((error as? URLError)?.code ?? .unknown)
        }
    }

    static func chatURLRequest(
        _ payload  : ChatRequest,
        stream     : Bool,
        at endpoint: CLIProxyEndpoint,
        key        : String?
    ) -> URLRequest {
        var urlRequest = Self.request("chat/completions", at: endpoint, key: key)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if stream {
            urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        }
        if let timeout = payload.timeoutSeconds, timeout.isFinite, timeout > 0 {
            urlRequest.timeoutInterval = min(max(timeout, 1), 600)
        }
        if let sessionID = payload.sessionID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !sessionID.isEmpty {
            urlRequest.setValue(sessionID, forHTTPHeaderField: "X-Session-ID")
            urlRequest.setValue(sessionID, forHTTPHeaderField: "X-Session-Affinity")
        }

        var body: [String: JSONValue] = [
            "model"   : .string(payload.model),
            "messages": .array(payload.messages),
            "stream"  : .bool(stream),
        ]
        if stream {
            body["stream_options"] = .object(["include_usage": .bool(true)])
        }
        if let effort = payload.reasoningEffort, !effort.id.isEmpty {
            body["reasoning_effort"] = .string(effort.id)
        }
        urlRequest.httpBody = try? JSONEncoder().encode(JSONValue.object(body))
        return urlRequest
    }

    /// Maps an HTTP failure into a secret-free `CLIProxyError`, inspecting `Retry-After` and structured JSON error codes.
    static func classifyHTTPFailure(
        status : Int,
        headers: [AnyHashable: Any],
        body   : Data,
        sentKey: Bool,
        now    : Date = .now
    ) -> CLIProxyError {
        switch status {
        case 300..<400:
            return .redirected
        case 401, 403:
            if Self.looksLikeQuotaExhausted(body: body) {
                return .quotaExhausted(resetsAt: Self.parseResetDate(headers: headers, body: body, now: now))
            }
            return .unauthorized(status: status, sentKey: sentKey)
        case 402:
            return .quotaExhausted(resetsAt: Self.parseResetDate(headers: headers, body: body, now: now))
        case 429:
            let retryAfter = Self.parseRetryAfter(headers: headers, now: now)
            if Self.looksLikeQuotaExhausted(body: body) {
                return .quotaExhausted(resetsAt: Self.parseResetDate(headers: headers, body: body, now: now))
            }
            return .rateLimited(retryAfter: retryAfter)
        case 500, 502, 503, 504:
            return .serviceUnavailable(status: status, retryAfter: Self.parseRetryAfter(headers: headers, now: now))
        default:
            return .http(status: status)
        }
    }

    static func parseRetryAfter(
        headers: [AnyHashable: Any],
        now    : Date = .now
    ) -> TimeInterval? {
        guard let raw = headerValue("Retry-After", in: headers)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        if let seconds = TimeInterval(raw), seconds.isFinite, seconds >= 0 {
            return seconds
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        if let date = formatter.date(from: raw) {
            return max(0, date.timeIntervalSince(now))
        }
        return nil
    }

    private static func headerValue(_ name: String, in headers: [AnyHashable: Any]) -> String? {
        for (key, value) in headers {
            if let keyString = key as? String, keyString.caseInsensitiveCompare(name) == .orderedSame {
                return value as? String
            }
        }
        return nil
    }

    private static func looksLikeQuotaExhausted(body: Data) -> Bool {
        guard !body.isEmpty,
              let root = try? JSONDecoder().decode(JSONValue.self, from: body) else {
            return false
        }
        let errorObj = root["error"] ?? root
        let code = (errorObj["code"]?.stringValue ?? "").lowercased()
        let type = (errorObj["type"]?.stringValue ?? "").lowercased()
        let message = (errorObj["message"]?.stringValue ?? "").lowercased()
        return code.contains("insufficient_quota")
            || code.contains("quota_exceeded")
            || code == "quota_exhausted"
            || code == "model_cooldown"
            || type.contains("insufficient_quota")
            || type.contains("quota")
            || message.contains("quota exceeded")
            || message.contains("insufficient quota")
            || message.contains("exhausted")
    }

    private static func parseResetDate(
        headers: [AnyHashable: Any],
        body   : Data,
        now    : Date
    ) -> Date? {
        if let root = try? JSONDecoder().decode(JSONValue.self, from: body) {
            let errorObj = root["error"] ?? root
            if let seconds = errorObj["reset_seconds"]?.doubleValue, seconds.isFinite, seconds > 0 {
                return now.addingTimeInterval(seconds)
            }
            if let resetAt = CLIProxyLimitsParser.parseDate(errorObj["reset_at"] ?? errorObj["resets_at"]) {
                return resetAt
            }
        }
        if let retryAfter = parseRetryAfter(headers: headers, now: now), retryAfter > 0 {
            return now.addingTimeInterval(retryAfter)
        }
        return nil
    }

    private func fetchChatBody(for request: URLRequest, sentKey: Bool) async throws -> Data {
        let (bytes, response) = try await streamingSession.bytes(for: request, delegate: RedirectRefusal())
        defer { bytes.task.cancel() }

        guard let http = response as? HTTPURLResponse else {
            throw CLIProxyError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let errorBody = try await readBoundedErrorBody(bytes)
            throw Self.classifyHTTPFailure(
                status : http.statusCode,
                headers: http.allHeaderFields,
                body   : errorBody,
                sentKey: sentKey
            )
        }
        guard response.expectedContentLength <= Self.maximumAnswerSize else {
            throw CLIProxyError.tooLarge
        }
        var data = Data()
        for try await byte in bytes {
            try Task.checkCancellation()
            guard data.count < Self.maximumAnswerSize else { throw CLIProxyError.tooLarge }
            data.append(byte)
        }
        return data
    }

    private func readBoundedErrorBody(_ bytes: URLSession.AsyncBytes) async throws -> Data {
        var data = Data()
        for try await byte in bytes {
            guard data.count < Self.maximumErrorBodySize else { break }
            data.append(byte)
        }
        return data
    }
}
