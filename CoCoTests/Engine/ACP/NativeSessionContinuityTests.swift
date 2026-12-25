#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct NativeSessionContinuityTests {

    @Test("ACPAgentCapabilities defaults resumeSession and forkSession to false and backward-decodes legacy JSON")
    func capabilitiesBackwardDecoding() throws {
        let defaults = ACPAgentCapabilities()
        #expect(defaults.loadSession == false)
        #expect(defaults.resumeSession == false)
        #expect(defaults.forkSession == false)

        let legacyJSON = #"{"loadSession":true,"imageInput":true,"supportsMCPHTTP":false,"supportsMCPSSE":true}"#
        let decoded = try JSONDecoder().decode(ACPAgentCapabilities.self, from: Data(legacyJSON.utf8))
        #expect(decoded.loadSession == true)
        #expect(decoded.resumeSession == false)
        #expect(decoded.forkSession == false)
        #expect(decoded.imageInput == true)
        #expect(decoded.supportsMCPSSE == true)

        let jsonWithResume = JSONValue.object([
            "loadSession": .bool(false),
            "sessionCapabilities": .object([
                "resume": .object([:]),
                "fork": .bool(true),
            ]),
        ])
        let parsed = ACPAgentCapabilities(json: jsonWithResume)
        #expect(parsed.loadSession == false)
        #expect(parsed.resumeSession == true)
        #expect(parsed.forkSession == true)
    }

    @Test("ACPClient returns remoteSessionID for established server sessions and clears it on disconnect")
    func acpClientRemoteSessionID() async throws {
        let transport = ScriptedACPTransport { message, transport in
            guard let method = message["method"]?.stringValue,
                  let id = message["id"] else { return }
            if method == "initialize" {
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "id": id,
                    "result": .object([
                        "protocolVersion": .number(Double(ACPProtocolVersion.current)),
                    ]),
                ]))
            } else if method == "session/new" {
                try? await transport.emitJSON(.object([
                    "jsonrpc": .string("2.0"),
                    "id": id,
                    "result": .object([
                        "sessionId": .string("acp-remote-789"),
                    ]),
                ]))
            }
        }

        let client = ACPClient(provider: .antigravity, transport: transport)
        try await client.connect()
        #expect(await client.remoteSessionID(for: "unknown") == nil)

        let sessionID = try await client.newSession(cwd: "/tmp", mcpServers: [])
        #expect(await client.remoteSessionID(for: sessionID) == "acp-remote-789")

        await client.disconnect()
        #expect(await client.remoteSessionID(for: sessionID) == nil)
    }
}
#endif
