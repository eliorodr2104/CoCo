import Foundation

/// Incremental, line-buffered parser for OpenAI-compatible SSE chat completion streams
/// and non-streaming JSON completion responses.
nonisolated struct CLIProxySSEParser: Sendable {

    enum Event: Sendable, Equatable {
        case contentDelta(String)
        case thoughtDelta(String)
        case finishReason(String)
        case usage(TurnUsage)
        case error(message: String, code: String?)
        case done

        /// Nothing more of the answer comes after it.
        var isEnd: Bool {
            switch self {
                case .finishReason, .error, .done:         true
                case .contentDelta, .thoughtDelta, .usage: false
            }
        }
    }

    struct NonStreamingResponse: Sendable, Equatable {
        let text        : String
        let thought     : String?
        let finishReason: String
        let usage       : TurnUsage?
        let model       : String?
    }

    private var buffer = Data()
    private var hasSeenStart = false

    /// Of a line that has not ended yet.
    var pendingByteCount: Int { buffer.count }

    mutating func push(_ data: Data) -> [Event] {
        guard !data.isEmpty else { return [] }
        buffer.append(data)
        return drainCompleteLines()
    }

    mutating func finish() -> [Event] {
        guard !buffer.isEmpty else { return [] }
        let line = String(decoding: buffer, as: UTF8.self)
        buffer.removeAll(keepingCapacity: false)
        return parseLine(line)
    }

    private mutating func drainCompleteLines() -> [Event] {
        var events: [Event] = []
        while let newlineIndex = buffer.firstIndex(of: 0x0A) {
            var lineData = buffer[buffer.startIndex..<newlineIndex]
            buffer.removeSubrange(buffer.startIndex...newlineIndex)
            if lineData.last == 0x0D {
                lineData = lineData.dropLast()
            }
            let line = String(decoding: lineData, as: UTF8.self)
            events.append(contentsOf: parseLine(line))
        }
        return events
    }

    private mutating func parseLine(_ rawLine: String) -> [Event] {
        var line = rawLine
        if !hasSeenStart {
            hasSeenStart = true
            if line.hasPrefix("\u{FEFF}") {
                line.removeFirst()
            }
        }
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix(":") else { return [] }
        guard trimmed.hasPrefix("data:") else { return [] }

        var payload = trimmed.dropFirst("data:".count)
        if payload.first == " " {
            payload = payload.dropFirst()
        }
        let content = String(payload).trimmingCharacters(in: .whitespaces)
        guard !content.isEmpty else { return [] }
        if content == "[DONE]" {
            return [.done]
        }
        guard let data = content.data(using: .utf8),
              let json = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            return [.error(message: "Malformed SSE payload.", code: "malformed_sse")]
        }
        return Self.events(from: json)
    }

    static func events(from json: JSONValue) -> [Event] {
        if let error = json["error"] {
            let code = error["code"]?.stringValue ?? error["type"]?.stringValue
            let message = error["message"]?.stringValue ?? "Upstream streaming error."
            return [.error(message: message, code: code)]
        }

        var events: [Event] = []
        if let choice = json["choices"]?.arrayValue?.first {
            if let delta = choice["delta"] {
                if let thought = Self.extractText(delta["reasoning_content"] ?? delta["reasoning"]),
                   !thought.isEmpty {
                    events.append(.thoughtDelta(thought))
                }
                if let text = Self.extractText(delta["content"]), !text.isEmpty {
                    events.append(.contentDelta(text))
                }
            }
            if let finish = choice["finish_reason"]?.stringValue, !finish.isEmpty {
                events.append(.finishReason(finish))
            }
        }
        if let usage = Self.parseUsage(json["usage"], model: json["model"]?.stringValue) {
            events.append(.usage(usage))
        }
        return events
    }

    static func parseNonStreamingResponse(from data: Data) throws(CLIProxyError) -> NonStreamingResponse {
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            throw .invalidResponse
        }
        if let error = json["error"] {
            let code = (error["code"]?.stringValue ?? error["type"]?.stringValue ?? "").lowercased()
            if code.contains("quota") || code == "model_cooldown" {
                throw .quotaExhausted(resetsAt: CLIProxyClient.resetDate(after: error["reset_seconds"]))
            }
            throw .invalidResponse
        }
        guard let choice = json["choices"]?.arrayValue?.first,
              let message = choice["message"] else {
            throw .invalidResponse
        }
        let text = extractText(message["content"]) ?? ""
        let thought = extractText(message["reasoning_content"] ?? message["reasoning"])
        let finishReason = choice["finish_reason"]?.stringValue ?? "end_turn"
        let model = json["model"]?.stringValue
        let usage = parseUsage(json["usage"], model: model)
        return NonStreamingResponse(
            text        : text,
            thought     : thought,
            finishReason: finishReason,
            usage       : usage,
            model       : model
        )
    }

    static func parseUsage(_ value: JSONValue?, model: String?) -> TurnUsage? {
        guard let value, value.objectValue != nil else { return nil }
        let promptTokens = count(value["prompt_tokens"] ?? value["input_tokens"])
        let cachedTokens = count(value["prompt_tokens_details"]?["cached_tokens"] ?? value["cached_tokens"])
        let outputTokens = count(value["completion_tokens"] ?? value["output_tokens"])
        guard promptTokens != nil || cachedTokens != nil || outputTokens != nil else { return nil }

        let inputTokens = promptTokens.map { prompt in
            max(0, prompt - (cachedTokens ?? 0))
        }
        return TurnUsage(
            inputTokens : inputTokens,
            cachedTokens: cachedTokens,
            outputTokens: outputTokens,
            model       : model
        )
    }

    private static func extractText(_ value: JSONValue?) -> String? {
        guard let value else { return nil }
        if let string = value.stringValue {
            return string
        }
        if let array = value.arrayValue {
            let joined = array.compactMap { part -> String? in
                if let text = part.stringValue { return text }
                return part["text"]?.stringValue
            }.joined()
            return joined.isEmpty ? nil : joined
        }
        return nil
    }

    private static func count(_ value: JSONValue?) -> Int? {
        value?.intValue.flatMap { $0 >= 0 ? $0 : nil }
    }
}
