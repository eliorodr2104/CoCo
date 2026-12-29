import Foundation

/// JSON-RPC over an `ACPTransport`: matches answers to questions, and hands over whatever else comes in one at a time,
/// in the order it came. A question is answered only after everything said before the answer was handed over.
actor JSONRPCPeer {

    /// Something the other side says by itself. It waits for an answer when it has an `id`.
    struct Message: Sendable {

        let id    : ACPRequestID?
        let method: String
        let params: JSONValue
    }

    private let transport: any ACPTransport
    private let recognize: @Sendable (JSONValue) -> ProviderError?
    private var waiting  : [Int: AsyncStream<Result<JSONValue, ProviderError>>.Continuation] = [:]
    private var nextID   = 1
    private var isOver   = false

    /// `recognize` may see more in the `error` of an answer than its code and its words.
    init(
        transport: any ACPTransport,
        recognize: @escaping @Sendable (JSONValue) -> ProviderError? = { _ in nil }
    ) {
        self.transport = transport
        self.recognize = recognize
    }

    /// `onMessage` gets nil once, when the other side is gone, and before the questions left open fail for it.
    /// `onUnreadable` gets the size of a line that is no JSON.
    func start(
        onUnreadable: @escaping @Sendable (Int) async -> Void = { _ in },
        onMessage   : @escaping @Sendable (Message?) async -> Void
    ) async throws(ProviderError) {
        try await transport.start()
        let lines = transport.incomingLines
        Task { [weak self] in
            let decoder = JSONDecoder()
            for await line in lines {
                guard let json = try? decoder.decode(JSONValue.self, from: line) else {
                    await onUnreadable(line.count)
                    continue
                }
                if let message = await self?.take(json) { await onMessage(message) }
            }
            await onMessage(nil)
            await self?.finish()
        }
    }

    /// Questions still open fail with `error` at once, or else when the other side is gone.
    func stop(failing error: ProviderError? = nil) async {
        if let error {
            for answer in waiting.values { answer.yield(.failure(error)) }
        }
        await transport.stop()
    }

    /// Questions go out in the order they are asked. Without a `limit` the answer may take as long as it does. `onSent`
    /// gets the ID of the question once it is out.
    @discardableResult
    func ask(
        _ method    : String,
        _ params    : [String: JSONValue] = [:],
        within limit: Duration? = .seconds(20),
        onSent      : @Sendable (Int) async -> Void = { _ in }
    ) async throws(ProviderError) -> JSONValue {
        guard !isOver else { throw .processNotRunning }

        let id = nextID
        nextID += 1
        let (answers, answer) = AsyncStream<Result<JSONValue, ProviderError>>.makeStream()
        waiting[id] = answer
        defer { waiting[id] = nil }
        let timer = limit.map { limit in
            Task {
                try await Task.sleep(for: limit)
                answer.yield(.failure(.timeout(method: method)))
            }
        }
        defer { timer?.cancel() }

        // Before anything else is waited for, so what is said next never overtakes it.
        try await send(["id": .number(Double(id)), "method": .string(method), "params": .object(params)])
        await onSent(id)
        // In a task of its own, as the one that asks may be cancelled while the agent still works on it.
        guard let result = await Task(operation: { await answers.first { _ in true } }).value else {
            throw .processNotRunning
        }
        return try result.get()
    }

    func tell(
        _ method: String,
        _ params: [String: JSONValue]? = nil
    ) async throws(ProviderError) {
        var fields = ["method": JSONValue.string(method)]
        fields["params"] = params.map(JSONValue.object)
        try await send(fields)
    }

    func answer(_ id: ACPRequestID, with result: JSONValue) async {
        try? await send(["id": id.jsonValue, "result": result])
    }

    func refuse(_ message: Message) async {
        guard let id = message.id else { return }

        let error: JSONValue = .object([
            "code"   : .number(-32601),
            "message": .string("Method not implemented by CoCo: \(message.method)"),
        ])
        try? await send(["id": id.jsonValue, "error": error])
    }

    private func send(_ fields: [String: JSONValue]) async throws(ProviderError) {
        let data: Data
        do {
            data = try JSONEncoder().encode(JSONValue.object(fields.merging(["jsonrpc": .string("2.0")]) { $1 }))
        } catch {
            throw .encodingFailed(error.localizedDescription)
        }
        try await transport.sendLine(data)
    }

    /// Settles the question `json` answers, or returns what it says.
    private func take(_ json: JSONValue) -> Message? {
        if let method = json["method"]?.stringValue {
            return Message(id: ACPRequestID(json["id"]), method: method, params: json["params"] ?? .null)
        }
        guard let id = json["id"]?.intValue else { return nil }

        let failure = json["error"].map { error in
            recognize(error) ?? .rpcError(
                code   : error["code"]?.intValue ?? -1,
                message: error["message"]?.stringValue ?? "Unknown RPC error"
            )
        }
        waiting[id]?.yield(failure.map { .failure($0) } ?? .success(json["result"] ?? .null))
        return nil
    }

    private func finish() {
        isOver = true
        for answer in waiting.values { answer.finish() }
    }
}
