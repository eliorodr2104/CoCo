#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// Drives both command line clients with scripted tools: no process is started.
nonisolated struct CLIClientTests {

    private final class Launches: Sendable {
        let commands = Mutex<[CLICommand]>([])
        let tools    = Mutex<[ScriptedCLITool]>([])

        /// Hands out a tool for each launch; `isInstant` ones have already finished.
        func launch(_ command: CLICommand, isInstant: Bool) -> any CLIRunning {
            let tool = ScriptedCLITool()
            commands.withLock { $0.append(command) }
            tools.withLock { $0.append(tool) }
            if isInstant {
                Task { await tool.exit() }
            }
            return tool
        }
    }

    private static let bridges: [ModelProvider] = [.claudeCode, .codex]

    private static func connected(
        _ provider: ModelProvider,
        _ launches: Launches,
        isInstant : Bool
    ) async throws -> (client: any ACPClientProtocol, session: String) {
        // Only looked up, never run.
        let shell = "/bin/sh"
        let client: any ACPClientProtocol = if provider == .codex {
            CodexCLIClient(
                profile: ACPAgentProfile(provider: .codex, bridge: .codexCLI, executable: shell),
                launch : { command throws(ACPError) in launches.launch(command, isInstant: isInstant) }
            )
        } else {
            ClaudeCLIClient(
                profile: ACPAgentProfile(provider: .claudeCode, bridge: .claudeCLI, executable: shell),
                launch : { command throws(ACPError) in launches.launch(command, isInstant: isInstant) }
            )
        }
        try await client.connect()
        return (client, try await client.newSession(cwd: "/", mcpServers: []))
    }

    private static func waitForLaunches(_ count: Int, _ launches: Launches) async throws -> ScriptedCLITool {
        for _ in 0..<300 {
            if let tool = launches.tools.withLock({ $0.count >= count ? $0[count - 1] : nil }) { return tool }
            try await Task.sleep(for: .milliseconds(10))
        }
        return try #require(nil as ScriptedCLITool?)
    }

    @Test("The chosen effort reaches the tool under its real flag, and one it does not take is left out", arguments: [
        (ModelProvider.claudeCode, ReasoningEffort.xhigh, ["--effort", "xhigh"]),
        (.claudeCode, .ultra, []),
        (.codex, .ultra, ["-c", #"model_reasoning_effort="ultra""#]),
        (.codex, .low, ["-c", #"model_reasoning_effort="low""#]),
    ])
    func passesEffort(provider: ModelProvider, effort: ReasoningEffort, expected: [String]) async throws {
        let launches = Launches()
        let (client, session) = try await Self.connected(provider, launches, isInstant: true)
        try await client.configureSession(
            sessionID: session,
            selection: ModelSelection(provider: provider, model: "m", effort: effort)
        )
        _ = try await client.prompt(sessionID: session, blocks: [.text("hello")])

        let arguments = try #require(launches.commands.withLock { $0.first }).arguments
        if let flag = expected.first {
            let index = try #require(arguments.firstIndex(of: flag))
            #expect(Array(arguments[index...].prefix(2)) == expected)
        } else {
            #expect(!arguments.contains("--effort"))
        }
    }

    @Test("A quoted message reaches the tool whole", arguments: bridges)
    func passesQuotes(provider: ModelProvider) async throws {
        let launches = Launches()
        let (client, session) = try await Self.connected(provider, launches, isInstant: true)
        let quotes = [
            MessageQuote(messageID: UUID(), authorID: UUID(), text: "--flag\n$(rm)", note: "a \"note\""),
            MessageQuote(messageID: UUID(), authorID: nil, text: "b"),
        ]
        let text = QuoteDelivery.text(of: "- do it", quoting: quotes)
        _ = try await client.prompt(sessionID: session, blocks: [.text(text)])

        let command = try #require(launches.commands.withLock { $0.first })
        #expect(command.input == Data(text.utf8))
    }

    @Test("Codex takes a message that looks like an option as a message, in a new thread and a resumed one")
    func endsCodexOptions() async throws {
        let launches = Launches()
        let (client, session) = try await Self.connected(.codex, launches, isInstant: false)
        for (turn, text) in ["--help", "- resume"].enumerated() {
            let sent = Task { try await client.prompt(sessionID: session, blocks: [.text(text)]) }
            let tool = try await Self.waitForLaunches(turn + 1, launches)
            tool.emit(#"{"type":"thread.started","thread_id":"t1"}"#)
            await tool.exit()
            _ = try await sent.value
        }

        let commands = launches.commands.withLock { $0 }
        #expect(commands.first?.arguments.suffix(2) == ["--", "-"])
        #expect(commands.last?.arguments.contains("resume") == true)
        #expect(commands.last?.arguments.suffix(3) == ["--", "t1", "-"])
        #expect(commands.map(\.input) == [Data("--help".utf8), Data("- resume".utf8)])
    }

    @Test("Claude says how full its context is as it works, and when it compacts it")
    func claudeTellsItsContext() async throws {
        let launches = Launches()
        let (client, session) = try await Self.connected(.claudeCode, launches, isInstant: false)
        let sent = Task { try await client.prompt(sessionID: session, blocks: [.text("hi")]) }
        let tool = try await Self.waitForLaunches(1, launches)
        tool.emit(#"{"type":"assistant","message":{"content":[],"usage":{"input_tokens":5,"cache_read_input_tokens":1000}}}"#)
        tool.emit(#"{"type":"assistant","parent_tool_use_id":"t","message":{"content":[],"usage":{"input_tokens":9000}}}"#)
        tool.emit(#"{"type":"system","subtype":"compact_boundary"}"#)
        await tool.exit()
        _ = try await sent.value

        var seen: [ACPSessionUpdate] = []
        for await update in client.updates {
            switch update {
            case .contextUpdated, .contextCompacted: seen.append(update)
            default: break
            }
            if seen.count == 2 { break }
        }
        #expect(seen == [.contextUpdated(sessionID: session, tokens: 1_005, window: nil), .contextCompacted(sessionID: session)])
    }

    @Test("Claude is told the kind of each remote MCP server, and one it leaves out is shown once")
    func givesClaudeItsServers() async throws {
        let written = Mutex<[JSONValue]>([])
        let client  = ClaudeCLIClient(
            profile: ACPAgentProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "/bin/sh"),
            launch : { command throws(ACPError) in
                // The file is gone after the turn.
                if let flag = command.arguments.firstIndex(of: "--mcp-config"),
                   let mode = try? FileManager.default.attributesOfItem(atPath: command.arguments[flag + 1])[.posixPermissions] as? Int,
                   mode == 0o600,
                   let data = FileManager.default.contents(atPath: command.arguments[flag + 1]),
                   let json = try? JSONDecoder().decode(JSONValue.self, from: data) {
                    written.withLock { $0.append(json) }
                }
                let tool = ScriptedCLITool()
                tool.emit(#"{"type":"system","subtype":"init","mcp_server_errors":[{"name":"web","type":"invalid_config","message":"Bad header"}]}"#)
                Task { await tool.exit() }
                return tool
            }
        )
        try await client.connect()
        let url     = try #require(URL(string: "https://example.com/mcp"))
        let session = try await client.newSession(cwd: "/", mcpServers: [
            MCPServerConfig(name: "web", transport: .http(url: url, headers: ["A": "1"])),
            MCPServerConfig(name: "events", transport: .sse(url: url, headers: [:])),
            MCPServerConfig(name: "local", transport: .stdio(command: "mcp", args: [], env: [:])),
        ])
        for _ in 0..<2 { _ = try await client.prompt(sessionID: session, blocks: [.text("hi")]) }
        await client.disconnect()

        let servers = try #require(written.withLock { $0.first }?["mcpServers"])
        #expect(servers["web"]?["type"] == .string("http"))
        #expect(servers["web"]?["url"] == .string(url.absoluteString))
        #expect(servers["web"]?["headers"]?["A"] == .string("1"))
        #expect(servers["events"]?["type"] == .string("sse"))
        #expect(servers["local"]?["command"] == .string("mcp"))

        var skipped: [ACPToolCallUpdate] = []
        for await update in await client.updates {
            if case .toolCallUpdate(_, let call) = update { skipped.append(call) }
        }
        #expect(skipped.count == 1)
        #expect(skipped.first?.status == .failed && skipped.first?.output == "Bad header")
        #expect(skipped.first?.title?.contains("web") == true)
    }

    @Test("Cancel ends a running tool and returns only once it is gone", arguments: bridges)
    func cancelWaitsForTheTool(provider: ModelProvider) async throws {
        let launches = Launches()
        let (client, session) = try await Self.connected(provider, launches, isInstant: false)
        let turn = Task { try await client.prompt(sessionID: session, blocks: [.text("long work")]) }
        let tool = try await Self.waitForLaunches(1, launches)

        let hasReturned = Mutex(false)
        let cancelling = Task {
            try await client.cancel(sessionID: session)
            hasReturned.withLock { $0 = true }
        }
        while await tool.stopRequests == 0 { await Task.yield() }
        try await Task.sleep(for: .milliseconds(50))
        #expect(!hasReturned.withLock { $0 })

        // A message sent meanwhile starts its own tool only after this one.
        let next = Task { try await client.prompt(sessionID: session, blocks: [.text("next")]) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(launches.tools.withLock { $0.count } == 1)

        await tool.exit(130)
        try await cancelling.value
        #expect(hasReturned.withLock { $0 })
        // Being stopped is not a failure, whatever the exit status.
        #expect(try await turn.value == "cancelled")

        await (try Self.waitForLaunches(2, launches)).exit()
        #expect(try await next.value == "end_turn")
    }

    @Test("A tool that fails by itself is still an error", arguments: bridges)
    func failureIsAnError(provider: ModelProvider) async throws {
        let launches = Launches()
        let (client, session) = try await Self.connected(provider, launches, isInstant: false)
        let turn = Task { try await client.prompt(sessionID: session, blocks: [.text("hello")]) }
        await (try Self.waitForLaunches(1, launches)).exit(1)
        await #expect(throws: ACPError.self) { try await turn.value }
    }

    // MARK: - Attachments

    private static let files: [ACPContentBlock] = [
        .text("Look"),
        .resource(uri: "file:///p/a.swift", name: "a.swift", mimeType: "text/plain", contents: .text("let a = 1")),
        .image(base64Data: Data("picture".utf8).base64EncodedString(), mimeType: "image/png"),
        .resourceLink(uri: "file:///p/my%20%5Bold%5D%20backup.zip", name: "my [old] backup.zip", mimeType: nil),
    ]

    private static func command(
        for provider: ModelProvider,
        _ blocks    : [ACPContentBlock]
    ) async throws -> CLICommand {
        let launches = Launches()
        let (client, session) = try await connected(provider, launches, isInstant: true)
        _ = try await client.prompt(sessionID: session, blocks: blocks)
        return try #require(launches.commands.withLock { $0.first })
    }

    @Test("Claude reads the files as content blocks, and may open the linked one and nothing else")
    func givesClaudeTheFiles() async throws {
        let pdf = ACPContentBlock.resource(
            uri: "file:///p/r.pdf", name: "r.pdf", mimeType: "application/pdf", contents: .blob("UERG")
        )
        let command = try await Self.command(for: .claudeCode, Self.files + [pdf])
        #expect(command.arguments.contains("--input-format=stream-json"))
        #expect(!command.arguments.contains("--"))
        let rule = try #require(command.arguments.firstIndex(of: "--allowedTools"))
        #expect(command.arguments[rule + 1] == #"Read(//p/my \[old\] backup.zip)"#)

        let input = try #require(command.input)
        #expect(input.last == 0x0A && input.dropLast().firstIndex(of: 0x0A) == nil)
        let json    = try JSONDecoder().decode(JSONValue.self, from: input)
        let content = try #require(json["message"]?["content"]?.arrayValue)
        #expect(content.map { $0["type"]?.stringValue } == ["text", "text", "image", "text", "document"])
        #expect(content[1]["text"]?.stringValue?.contains("let a = 1") == true)
        #expect(content[2]["source"]?["media_type"]?.stringValue == "image/png")
        #expect(content[3]["text"]?.stringValue?.contains("not included") == true)
        #expect(content[4]["source"]?["data"]?.stringValue == "UERG")
    }

    @Test("Codex gets pictures as files, gone after the turn, and the rest on standard input")
    func givesCodexTheFiles() async throws {
        let command = try await Self.command(for: .codex, Self.files)
        #expect(command.arguments.last == "-")
        let flag = try #require(command.arguments.firstIndex(of: "--image"))
        #expect(command.arguments[flag + 2].hasPrefix("--"))
        let picture = command.arguments[flag + 1]
        #expect(picture.hasSuffix(".png") && !picture.contains(","))
        #expect(!FileManager.default.fileExists(atPath: picture))

        let input = String(decoding: try #require(command.input), as: UTF8.self)
        #expect(input.contains("Look") && input.contains("let a = 1") && input.contains("/p/my [old] backup.zip"))
    }

    @Test("Words alone go on standard input too, where no other process can list them", arguments: bridges)
    func hidesPlainPrompts(provider: ModelProvider) async throws {
        let command = try await Self.command(for: provider, [.text("hello there")])
        #expect(!command.arguments.contains { $0.contains("hello") })
        #expect(command.input == Data("hello there".utf8))
    }

    @Test("Codex reasoning is told once it is whole, and a file that is gone is not one that was edited")
    func readsCodexItems() async throws {
        let launches = Launches()
        let (client, session) = try await Self.connected(.codex, launches, isInstant: false)
        let sent = Task { try await client.prompt(sessionID: session, blocks: [.text("hi")]) }
        let tool = try await Self.waitForLaunches(1, launches)
        tool.emit(#"{"type":"item.started","item":{"id":"r","type":"reasoning","text":"Look"}}"#)
        tool.emit(#"{"type":"item.completed","item":{"id":"r","type":"reasoning","text":"Look first"}}"#)
        tool.emit(#"{"type":"item.completed","item":{"id":"f","type":"file_change","changes":[{"path":"a","kind":"delete"}]}}"#)
        tool.emit(#"{"type":"item.completed","item":{"id":"g","type":"file_change","changes":[{"path":"a","kind":"delete"},{"path":"b","kind":"add"}]}}"#)
        await tool.exit()
        _ = try await sent.value
        await client.disconnect()

        var thoughts: [String] = []
        var kinds   : [ACPToolCallUpdate.Kind?] = []
        for await update in client.updates {
            switch update {
            case .agentThoughtChunk(_, let text): thoughts.append(text)
            case .toolCallUpdate(_, let call):    kinds.append(call.kind)
            default:                              break
            }
        }
        #expect(thoughts == ["Look first\n\n"])
        #expect(kinds == [.delete, .edit])
    }

    @Test("A real tool reads more than a pipe holds, and one that never reads does no harm")
    func feedsStandardInput() async throws {
        let input = Data(repeating: 0x61, count: 300_000) + Data([0x0A])
        let cat   = try CLIProcess(
            CLICommand(executable: "/bin/cat", arguments: [], directory: "/", environment: [:], input: input)
        )
        var received = 0
        for await line in cat.lines { received += line.count }
        #expect(received == 300_000)

        let deaf = try CLIProcess(
            CLICommand(executable: "/usr/bin/true", arguments: [], directory: "/", environment: [:], input: input)
        )
        #expect(await deaf.result().status == 0)
        try await Task.sleep(for: .milliseconds(50))
    }
}
#endif
