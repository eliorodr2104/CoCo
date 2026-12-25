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
    private var waiting  : [Int: AsyncStream<Result<JSONValue, ACPError>>.Continuation] = [:]
    private var nextID   = 1

    init(transport: any ACPTransport) {
        self.transport = transport
    }

    /// `onMessage` gets nil once, when the other side is gone.
    func start(onMessage: @escaping @Sendable (Message?) async -> Void) async throws(ACPError) {
        try await transport.start()
        let lines = transport.incomingLines
        Task { [weak self] in
            for await line in lines {
                if let message = await self?.take(line) { await onMessage(message) }
            }
            await self?.failWaiting()
            await onMessage(nil)
        }
    }

    func stop() async {
        await transport.stop()
    }

    /// Questions go out in the order they are asked.
    @discardableResult
    func ask(
        _ method    : String,
        _ params    : [String: JSONValue] = [:],
        within limit: Duration = .seconds(20)
    ) async throws(ACPError) -> JSONValue {
        let id = nextID
        nextID += 1
        let (answers, answer) = AsyncStream<Result<JSONValue, ACPError>>.makeStream()
        waiting[id] = answer
        defer { waiting[id] = nil }
        let timer = Task {
            try await Task.sleep(for: limit)
            answer.yield(.failure(.timeout(method: method)))
        }
        defer { timer.cancel() }

        try await send(["id": .number(Double(id)), "method": .string(method), "params": .object(params)])
        // In a task of its own, as the one that asks may be cancelled while the agent still works on it.
        guard let result = await Task(operation: { await answers.first { _ in true } }).value else {
            throw .processNotRunning
        }
        return try result.get()
    }

    func tell(_ method: String) async throws(ACPError) {
        try await send(["method": .string(method)])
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

    private func send(_ fields: [String: JSONValue]) async throws(ACPError) {
        let data: Data
        do {
            data = try JSONEncoder().encode(JSONValue.object(fields.merging(["jsonrpc": .string("2.0")]) { $1 }))
        } catch {
            throw .encodingFailed(error.localizedDescription)
        }
        try await transport.sendLine(data)
    }

    /// Settles the question `line` answers, or returns what it says.
    private func take(_ line: Data) -> Message? {
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: line) else { return nil }

        if let method = json["method"]?.stringValue {
            return Message(id: ACPRequestID(json["id"]), method: method, params: json["params"] ?? .null)
        }
        guard let id = json["id"]?.intValue else { return nil }

        let failure = json["error"].map { error in
            ACPError.rpcError(
                code   : error["code"]?.intValue ?? -1,
                message: error["message"]?.stringValue ?? "Unknown RPC error"
            )
        }
        waiting[id]?.yield(failure.map { .failure($0) } ?? .success(json["result"] ?? .null))
        return nil
    }

    private func failWaiting() {
        for answer in waiting.values { answer.finish() }
    }
}
