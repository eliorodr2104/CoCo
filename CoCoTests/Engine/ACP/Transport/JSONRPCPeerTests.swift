import Foundation
import Synchronization
import Testing
@testable import CoCo

/// What the clients that share it rely on: order, limits, and how a question ends that gets no answer.
struct JSONRPCPeerTests {

    /// What the peer handed over, in order.
    nonisolated private final class Heard: Sendable {

        private let words = Mutex<[String]>([])
        var all: [String] { words.withLock { $0 } }
        func add(_ word: String) { words.withLock { $0.append(word) } }
    }

    private func open(
        recognize: @escaping @Sendable (JSONValue) -> ProviderError? = { _ in nil },
        onSend   : ScriptedACPTransport.SendHandler? = nil
    ) async throws -> (peer: JSONRPCPeer, transport: ScriptedACPTransport, heard: Heard) {
        let transport = ScriptedACPTransport(onSend: onSend)
        let peer      = JSONRPCPeer(transport: transport, recognize: recognize)
        let heard     = Heard()
        try await peer.start { heard.add("\($0) bytes") } onMessage: { heard.add($0?.method ?? "gone") }
        return (peer, transport, heard)
    }

    @Test("What cannot be read is told by its size, in its place, and an answer comes after all that was said before it")
    func keepsTheOrder() async throws {
        let (peer, _, heard) = try await open(onSend: { message, transport in
            guard let id = message["id"]?.intValue else { return }
            for line in [#"{"method":"one"}"#, "{no", #"{"id":"a","method":"two"}"#, #"{"id":\#(id),"result":7}"#] {
                await transport.emitRaw(Data(line.utf8))
            }
        })
        #expect(try await peer.ask("go", within: nil) == .number(7))
        #expect(heard.all == ["one", "3 bytes", "two"])
        await peer.stop()
    }

    @Test("A question is told by its ID once it is out, and what is told carries parameters only when there are any")
    func sends() async throws {
        let (peer, transport, heard) = try await open(onSend: { message, transport in
            guard let id = message["id"]?.intValue else { return }
            await transport.emitRaw(Data(#"{"id":\#(id),"result":null}"#.utf8))
        })
        try await peer.ask("first")
        try await peer.ask("second") { heard.add("sent \($0)") }
        try await peer.tell("plain")
        try await peer.tell("full", ["a": .bool(true)])
        #expect(heard.all == ["sent 2"])
        let sent = await transport.sentMessages().suffix(2)
        #expect(sent.map { $0["params"] } == [nil, .object(["a": .bool(true)])])
        await peer.stop()
    }

    @Test("A refusal keeps its code and words, unless more is seen in it", arguments: [
        ("{}", ProviderError.rpcError(code: -32000, message: "No")),
        (#"{"known":true}"#, .signInRequired(.codex)),
    ])
    func recognizesErrors(data: String, expected: ProviderError) async throws {
        let (peer, _, _) = try await open(recognize: { $0["data"]?["known"] == nil ? nil : .signInRequired(.codex) }) { message, transport in
            guard let id = message["id"]?.intValue else { return }
            await transport.emitRaw(Data(#"{"id":\#(id),"error":{"code":-32000,"message":"No","data":\#(data)}}"#.utf8))
        }
        await #expect(throws: expected) { try await peer.ask("go") }
        await peer.stop()
    }

    @Test("A question is given up in time, and only that one")
    func limitsAQuestion() async throws {
        let (peer, transport, _) = try await open()
        let patient = Task { try await peer.ask("patient", within: nil) }
        await transport.waitForSentCount(1)
        await #expect(throws: ProviderError.timeout(method: "hasty")) { try await peer.ask("hasty", within: .milliseconds(20)) }
        await transport.emitRaw(Data(#"{"id":1,"result":true}"#.utf8))
        #expect(try await patient.value == .bool(true))
        await peer.stop()
    }

    @Test("Stopping settles what is open, with the reason it is given", arguments: [ProviderError.cancelled, nil])
    func stops(reason: ProviderError?) async throws {
        let (peer, transport, _) = try await open()
        let question = Task { try await peer.ask("go", within: nil) }
        await transport.waitForSentCount(1)
        await peer.stop(failing: reason)
        await #expect(throws: reason ?? .processNotRunning) { try await question.value }
        #expect(await transport.didStop())
    }

    @Test("The end is told before what is open fails for it, and nothing is asked after it")
    func ends() async throws {
        let (peer, transport, heard) = try await open()
        let question = Task {
            defer { heard.add("failed") }
            try await peer.ask("go", within: nil)
        }
        await transport.waitForSentCount(1)
        await transport.closeIncoming()
        await #expect(throws: ProviderError.processNotRunning) { try await question.value }
        #expect(heard.all == ["gone", "failed"])
        // This transport would still take it, and nobody would ever answer.
        await #expect(throws: ProviderError.processNotRunning) { try await peer.ask("late", within: nil) }
        #expect(await transport.sentCount() == 1)
    }
}
