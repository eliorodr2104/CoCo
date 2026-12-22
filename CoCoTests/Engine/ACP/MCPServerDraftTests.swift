#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct MCPServerDraftTests {

    private func draft(
        _ endpoint: String,
        name      : String = ""
    ) -> MCPServerDraft {
        var draft = MCPServerDraft()
        draft.endpoint = endpoint
        draft.name     = name
        return draft
    }

    @Test("A command keeps its quoted arguments together")
    func commandLine() throws {
        let server = try draft(#"npx -y server-filesystem "/Users/me/My Files""#)
            .result(id: UUID(), others: []).server
        #expect(server.transport == .stdio(
            command: "npx",
            args   : ["-y", "server-filesystem", "/Users/me/My Files"],
            env    : [:]
        ))
        #expect(server.isEnabled)
    }

    @Test("An address is a remote server, and one ending in sse uses SSE unless told otherwise")
    func remoteKind() throws {
        let http = try #require(URL(string: "https://mcp.linear.app/mcp"))
        let sse  = try #require(URL(string: "https://mcp.linear.app/sse"))
        #expect(try draft(http.absoluteString).result(id: UUID(), others: []).server.transport == .http(url: http, headers: [:]))
        #expect(try draft(sse.absoluteString).result(id: UUID(), others: []).server.transport == .sse(url: sse, headers: [:]))

        var chosen = draft(sse.absoluteString)
        chosen.remote = .http
        #expect(try chosen.result(id: UUID(), others: []).server.transport == .http(url: sse, headers: [:]))

        // An address among the arguments does not make a command remote.
        #expect(!draft("npx mcp-remote https://example.com/sse").isRemote)
    }

    @Test(
        "A name is suggested from the command or the address",
        arguments: [
            ("npx -y @playwright/mcp@latest", "playwright"),
            ("npx -y @modelcontextprotocol/server-filesystem /tmp", "filesystem"),
            ("uvx mcp-server-git --repository .", "git"),
            ("/opt/homebrew/bin/github-mcp-server stdio", "github"),
            ("https://mcp.linear.app/mcp", "linear"),
            ("http://localhost:3000/mcp", "localhost"),
        ]
    )
    func suggestedName(
        endpoint: String,
        expected: String
    ) throws {
        #expect(draft(endpoint).suggestedName == expected)
        #expect(try draft(endpoint).result(id: UUID(), others: []).server.name == expected)
    }

    @Test("What cannot work is refused with its own problem")
    func problems() {
        let taken = MCPServerConfig(name: "Git", transport: .stdio(command: "git-mcp", args: [], env: [:]))
        #expect(throws: MCPServerDraft.Problem.endpointMissing) { try draft("  ").result(id: UUID(), others: []) }
        #expect(throws: MCPServerDraft.Problem.endpointInvalid) { try draft("ftp://example.com").result(id: UUID(), others: []) }
        #expect(throws: MCPServerDraft.Problem.endpointInvalid) { try draft("https://").result(id: UUID(), others: []) }
        #expect(throws: MCPServerDraft.Problem.unclosedQuote) { try draft("npx \"a b").result(id: UUID(), others: []) }
        #expect(throws: MCPServerDraft.Problem.nameTaken("git")) { try draft("x", name: " git ").result(id: UUID(), others: [taken]) }

        var secret = draft("npx server")
        secret.secretValue = "token"
        #expect(throws: MCPServerDraft.Problem.secretNameMissing) { try secret.result(id: UUID(), others: []) }
    }

    @Test("A secret leaves only its Keychain reference in the server")
    func secretStaysOut() throws {
        let id = UUID()
        var remote = draft("https://example.com/mcp")
        remote.secretValue = "Bearer 123"
        let result = try remote.result(id: id, others: [])
        let ref    = KeychainSecretStore.referenceKey(for: id, field: "Authorization")
        let url    = try #require(URL(string: "https://example.com/mcp"))
        #expect(result.secretRef == ref)
        #expect(result.server.transport == .http(url: url, headers: ["Authorization": ref]))
        #expect(result.server.secretRefs == [ref])
    }

    @Test("Editing gives back the same server, and its values go only when its kind changes")
    func editing() throws {
        let original = MCPServerConfig(
            name     : "Files",
            transport: .stdio(
                command: "/Applications/My Tool/run",
                args   : ["--path", #"C:\a "b""#, ""],
                env    : ["MODE": "fast"]
            ),
            isEnabled: false
        )
        var draft = MCPServerDraft(editing: original)
        #expect(try draft.result(id: original.id, others: [original]).server == original)

        draft.endpoint = "https://example.com/mcp"
        let url = try #require(URL(string: draft.endpoint))
        #expect(try draft.result(id: original.id, others: [original]).server.transport == .http(url: url, headers: [:]))
    }
}
#endif
