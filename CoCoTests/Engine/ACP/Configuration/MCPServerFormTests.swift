#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct MCPServerFormTests {

    private func form(_ change: (inout MCPServerForm) -> Void) -> MCPServerForm {
        var form = MCPServerForm()
        form.name = "Files"
        change(&form)
        return form
    }

    @Test("Variables go to the Keychain, and arguments keep their quoted parts together")
    func command() throws {
        let id   = UUID()
        let form = form {
            $0.command   = "npx"
            $0.arguments = #"-y server "/Users/me/My Files""#
            $0.variables = [.init(name: "TOKEN", value: "s3cret"), .init(name: "EMPTY"), .init()]
        }
        let result = try form.result(id: id, others: [])
        let ref    = KeychainSecretStore.referenceKey(for: id, field: "TOKEN")
        #expect(result.server.transport == .stdio(
            command: "npx",
            args   : ["-y", "server", "/Users/me/My Files"],
            env    : ["TOKEN": ref, "EMPTY": ""]
        ))
        #expect(result.secrets == [ref: "s3cret"])
        #expect(!String(decoding: try JSONEncoder().encode(result.server), as: UTF8.self).contains("s3cret"))
    }

    @Test("A header is a secret too")
    func header() throws {
        let id   = UUID()
        let form = form {
            $0.kind        = .sse
            $0.url         = " https://example.com/sse "
            $0.headerValue = "Bearer 1"
        }
        let result = try form.result(id: id, others: [])
        let ref    = KeychainSecretStore.referenceKey(for: id, field: "Authorization")
        let url    = try #require(URL(string: "https://example.com/sse"))
        #expect(result.server.transport == .sse(url: url, headers: ["Authorization": ref]) && result.secrets == [ref: "Bearer 1"])
    }

    @Test("What cannot work is refused with its own problem")
    func problems() {
        let taken = MCPServerConfig(name: "files", transport: .stdio(command: "x", args: [], env: [:]))
        func problem(_ others: [MCPServerConfig] = [], _ change: (inout MCPServerForm) -> Void) -> MCPServerDraft.Problem? {
            do throws(MCPServerDraft.Problem) {
                _ = try form(change).result(id: UUID(), others: others)
                return nil
            } catch {
                return error
            }
        }
        #expect(problem { $0.command = " " } == .endpointMissing)
        #expect(problem([taken]) { $0.command = "x" } == .nameTaken("Files"))
        #expect(problem { $0.command = "x"; $0.arguments = "\"a" } == .unclosedQuote)
        #expect(problem { $0.command = "x"; $0.variables = [.init(value: "v")] } == .secretNameMissing)
        #expect(problem { $0.command = "x"; $0.variables = [.init(name: "A=B", value: "v")] } == .variableInvalid("A=B"))
        #expect(problem { $0.command = "x"; $0.variables = [.init(name: "A"), .init(name: "A")] } == .variableInvalid("A"))
        #expect(problem { $0.kind = .http; $0.url = "file:///etc" } == .endpointInvalid)
    }
}
#endif
