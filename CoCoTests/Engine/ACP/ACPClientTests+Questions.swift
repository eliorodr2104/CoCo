#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// The forms an agent asks its questions with, from `elicitation/create` to the answer it gets.
extension ACPClientTests {

    nonisolated private static let one = #""type":"string","title":"Color","oneOf":[{"const":"r","title":"Red","description":"Warm"},{"const":"b","title":"Blue"}]"#
    nonisolated private static let many = #""type":"array","title":"Sizes","items":{"anyOf":[{"const":"s","title":"Small"},{"const":"l","title":"Large"}]}"#

    /// Connects to an agent whose prompts wait for the test. The client is used as the app knows it.
    private func open(asking handler: (any ProviderPermissionHandling)?) async throws -> (client: any ProviderClientProtocol, transport: ScriptedACPTransport) {
        let transport = ScriptedACPTransport { message, transport in
            guard message["method"]?.stringValue == "initialize", let id = message["id"]?.intValue else { return }
            await transport.emitRaw(Data(#"{"jsonrpc":"2.0","id":\#(id),"result":{"protocolVersion":1}}"#.utf8))
        }
        let client: any ProviderClientProtocol = ACPClient(provider: .antigravity, transport: transport, permissionHandler: handler)
        try await client.connect()
        return (client, transport)
    }

    private func ask(_ properties: String, required: String = "[]", id: Int = 9, session: String = "s", message: String = "Pick", on transport: ScriptedACPTransport) async {
        await transport.emitRaw(Data(
            #"{"jsonrpc":"2.0","id":\#(id),"method":"elicitation/create","params":{"mode":"form","sessionId":"\#(session)","message":"\#(message)","requestedSchema":{"type":"object","properties":{\#(properties)},"required":\#(required)}}}"#.utf8
        ))
    }

    /// The `result` the agent got for its request `id`, or nil when none came.
    private func result(_ id: Int = 9, on transport: ScriptedACPTransport) async -> JSONValue? {
        await sent(on: transport) { $0["method"] == nil && $0["id"]?.intValue == id }?["result"]
    }

    private func sent(on transport: ScriptedACPTransport, where isIt: (JSONValue) -> Bool) async -> JSONValue? {
        let limit = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < limit {
            if let message = await transport.sentMessages().first(where: isIt) { return message }
            await Task.yield()
        }
        return nil
    }

    private func json(_ text: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    @Test("CoCo says it can show forms only where somebody is there to answer them", arguments: [true, false])
    func saysWhatItCanShow(isAnswered: Bool) async throws {
        let person = ScriptedPerson()
        let (client, transport) = try await open(asking: isAnswered ? person.bridge : nil)
        let told = await transport.sentMessages().first?["params"]?["clientCapabilities"]
        #expect(told == (try json(isAnswered ? #"{"elicitation":{"form":{}}}"# : "{}")))

        // One that asks all the same is not left waiting.
        if !isAnswered {
            await ask(#""q":{\#(Self.one)}"#, on: transport)
            #expect(await result(on: transport) == (try json(#"{"action":"cancel"}"#)))
        }
        await client.disconnect()
    }

    @Test("What the person answers fills the form as the agent described it", arguments: [
        // One, several, and words of one's own, in a field each agent names its own way.
        (#""q":{\#(one)}"#, "[]", [.picked("b")], #"{"q":"b"}"#),
        (#""q":{\#(many)}"#, "[]", [.picked("s", "l")], #"{"q":["s","l"]}"#),
        (#""q":{\#(one)},"q_custom":{"type":"string"}"#, "[]", [.picked(other: "Green")], #"{"q_custom":"Green"}"#),
        (#""q":{\#(many)},"qOther":{"type":"string"}"#, "[]", [.picked("s", other: "XL")], #"{"q":["s"],"qOther":"XL"}"#),
        // Older ways to list the choices, and fields that have none.
        (#""q":{"type":"string","enum":["r","b"],"enumNames":["Red","Blue"]}"#, "[]", [.picked("r")], #"{"q":"r"}"#),
        (#""q":{"type":"array","items":{"type":"string","enum":["r","b"]}}"#, "[]", [.picked("b")], #"{"q":["b"]}"#),
        (#""q":{"type":"boolean"}"#, "[]", [.picked("false")], #"{"q":false}"#),
        (#""q":{"type":"string"}"#, #"["q"]"#, [.picked(other: "main")], #"{"q":"main"}"#),
        (#""q":{"type":"string"}"#, "[]", [.picked("")], "{}"),
        // Asked again until it is a number.
        (#""q":{"type":"integer"}"#, #"["q"]"#, [.picked(other: "a few"), .picked(other: "1.5"), .picked(other: "3")], #"{"q":3}"#),
        // The free text of the tenth question is not the first one's, and the second comes before the tenth.
        (
            #""q1":{\#(one)},"q10":{\#(one)},"q10_custom":{"type":"string"},"q2":{\#(one)}"#, "[]",
            [.picked("r"), .picked("b"), .picked(other: "Green")], #"{"q1":"r","q2":"b","q10_custom":"Green"}"#
        ),
        // What the agent needs is a question of its own, whatever its name.
        (#""q":{\#(one)},"q_reason":{"type":"string"}"#, #"["q_reason"]"#, [.picked("r"), .picked(other: "Warm")], #"{"q":"r","q_reason":"Warm"}"#),
    ] as [(String, String, [AgentInteraction.Resolution], String)])
    func fillsTheForm(properties: String, required: String, answers: [AgentInteraction.Resolution], content: String) async throws {
        let person = ScriptedPerson(answers: answers)
        let (client, transport) = try await open(asking: person.bridge)
        await ask(properties, required: required, on: transport)
        #expect(await result(on: transport) == (try json(#"{"action":"accept","content":\#(content)}"#)))
        #expect(person.questions.count == answers.count)
        #expect(person.sessions.allSatisfy { $0 == "s" })
        await client.disconnect()
    }

    @Test("A card says what is asked and what there is to choose, each once")
    func cardSaysTheQuestion() async throws {
        let person = ScriptedPerson()
        let (client, transport) = try await open(asking: person.bridge)
        await ask(#""q":{\#(Self.one)},"q_custom":{"type":"string"}"#, on: transport)
        #expect(await person.question()?.kind == .question(
            prompt: "Pick", detail: "Color",
            options: [.init(id: "r", label: "Red", detail: "Warm"), .init(id: "b", label: "Blue")],
            allowsMultipleSelection: false, allowsOther: true
        ))
        await ask(#""a":{\#(Self.many),"description":"Which sizes?"},"b":{\#(Self.one)}"#, id: 10, on: transport)
        #expect(await person.question(2)?.kind == .question(
            prompt: "Sizes", detail: "Which sizes?",
            options: [.init(id: "s", label: "Small"), .init(id: "l", label: "Large")],
            allowsMultipleSelection: true, allowsOther: false
        ))
        // Antigravity's own words over a single question, which is then in its title.
        await ask(#""q1":{\#(Self.one)}"#, id: 11, message: "The agent has a question.", on: transport)
        #expect(await person.question(3)?.kind == .question(
            prompt: "Color", detail: nil,
            options: [.init(id: "r", label: "Red", detail: "Warm"), .init(id: "b", label: "Blue")],
            allowsMultipleSelection: false, allowsOther: false
        ))
        await client.disconnect()
    }

    @Test("A form with nothing to fill in is not accepted unless the person does", arguments: [
        (.picked("accept"), #"{"action":"accept","content":{}}"#), (.picked("decline"), #"{"action":"decline"}"#), (.cancelled, #"{"action":"cancel"}"#),
    ] as [(AgentInteraction.Resolution, String)])
    func asksForAYes(answer: AgentInteraction.Resolution, outcome: String) async throws {
        let person = ScriptedPerson(answers: [answer])
        let (client, transport) = try await open(asking: person.bridge)
        await ask("", on: transport)
        #expect(await result(on: transport) == (try json(outcome)))
        #expect(person.questions.count == 1)
        await client.disconnect()
    }

    @Test("Skipping one question cancels the form, and what no card can ask for is cancelled without one")
    func cancelsTheForm() async throws {
        let person = ScriptedPerson(answers: [.picked("r"), .cancelled])
        let (client, transport) = try await open(asking: person.bridge)
        await ask(#""a":{\#(Self.one)},"b":{\#(Self.one)},"c":{\#(Self.one)}"#, on: transport)
        #expect(await result(on: transport) == (try json(#"{"action":"cancel"}"#)))
        await ask(#""a":{"type":"object"}"#, required: #"["a"]"#, id: 10, on: transport)
        #expect(await result(10, on: transport) == (try json(#"{"action":"cancel"}"#)))
        #expect(person.questions.count == 2)
        await client.disconnect()
    }

    /// Everything after which nobody waits for an answer any more.
    enum Ending: CaseIterable, Sendable {
        case disconnected, processGone, turnOver, stopped, withdrawn
    }

    @Test("A card goes with whoever waits for it", arguments: Ending.allCases)
    func withdrawsTheCard(ending: Ending) async throws {
        let person = ScriptedPerson()
        let (client, transport) = try await open(asking: person.bridge)
        let turn   = Task { try await client.prompt(sessionID: "s", blocks: [.text("go")]) }
        let prompt = try #require(await sent(on: transport) { $0["method"]?.stringValue == "session/prompt" }?["id"]?.intValue)
        await ask(#""q":{\#(Self.one)}"#, on: transport)
        await ask(#""q":{\#(Self.one)}"#, id: 10, session: "other", on: transport)
        _ = try #require(await person.question(2))
        let mine = try #require(person.sessions.firstIndex(of: "s")) + 1
        #expect(person.settled.isEmpty)

        switch ending {
        case .disconnected: await client.disconnect()
        case .processGone:  await transport.closeIncoming()
        case .turnOver:     await transport.emitRaw(Data(#"{"jsonrpc":"2.0","id":\#(prompt),"result":{"stopReason":"end_turn"}}"#.utf8))
        case .stopped:      try await client.cancel(sessionID: "s")
        case .withdrawn:    await transport.emitRaw(Data(#"{"jsonrpc":"2.0","method":"$/cancel_request","params":{"requestId":9}}"#.utf8))
        }
        #expect(await person.outcome(mine) == .cancelled)
        if [.turnOver, .stopped, .withdrawn].contains(ending) {
            #expect(await result(on: transport) == (try json(#"{"action":"cancel"}"#)))
            // The other session's is still waited for.
            #expect(person.settled.count == 1)
        } else {
            #expect(await person.outcome(3 - mine) == .cancelled)
        }
        await client.disconnect()
        _ = await turn.result
    }
}
#endif
