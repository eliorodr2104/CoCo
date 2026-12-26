#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// The commands an error offers: what they are made of, and whose they are.
@MainActor
struct ConversationRecoveryCommandTests {

    private typealias Isolation = ConversationTurnIsolationTests

    /// What the chat offers after `error` from an agent whose executable is `executable`.
    private func commands(
        after error: ProviderError,
        executable : String
    ) async throws -> [String] {
        let source = InMemoryConversationSource()
        let folder = try Isolation().makeTempDir()
        defer { try? FileManager.default.removeItem(at: folder) }
        let client = Isolation.ScriptedFakeProviderClient(provider: .codex, promptHandler: { _, _ in .failure(error) })
        let vm     = ConversationViewModel(
            conversationID: UUID(),
            source        : source,
            workspace     : Isolation.NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profiles     : [.codex: ProviderProfile(provider: .codex, bridge: .acp, executable: executable)],
                profileStore : ProviderProfileStore(fileURL: nil),
                mcpStore     : MCPServerStore(fileURL: nil),
                clientFactory: { _, _, _ in client }
            )
        )
        vm.workingDirectoryProvider = { _ in folder }
        vm.composer.selectModel(ModelSelection(provider: .codex, model: "m"))
        vm.composer.draft = "hi"
        vm.sendOrQueue()
        #expect(await Isolation().waitUntil { !vm.composer.isAnswering })
        let failure = try #require(await source.exportState().events[vm.conversationID]?.last { $0.type == .executionFailed })
        return failure.suggestions.map(\.command)
    }

    @Test("A path is one word of the command, whatever it has in it", arguments: [
        "codex"              : "codex",
        "/opt/My Tools/codex": "'/opt/My Tools/codex'",
        "x; touch pwned"     : "'x; touch pwned'",
        "$(touch pwned)"     : "'$(touch pwned)'",
        "`touch pwned`"      : "'`touch pwned`'",
        "it's"               : "'it'\\''s'",
    ])
    func quoting(_ executable: String, _ word: String) async throws {
        #expect(try await commands(after: .executableNotFound(executable), executable: executable) == ["which \(word)"])
        #expect(try await commands(after: .timeout(method: "initialize"), executable: executable) == ["\(word) --version"])
    }

    @Test("A path in the home folder is written whole, as quotes would keep the shell from it")
    func home() async throws {
        let home = ("~" as NSString).expandingTildeInPath
        let word = try #require(ShellWords.quoted(home + "/my bin/codex"))
        #expect(try await commands(after: .timeout(method: "initialize"), executable: "~/my bin/codex") == ["\(word) --version"])
    }

    @Test("A path that cannot be written safely offers no command", arguments: ["codex\ntouch pwned", "-x", "a\u{202E}b"])
    func refused(_ executable: String) async throws {
        #expect(try await commands(after: .executableNotFound(executable), executable: executable).isEmpty)
        #expect(try await commands(after: .timeout(method: "initialize"), executable: executable).isEmpty)
    }

    @Test("The command of a chat that is being left does not run in the next one")
    func staleChat() async throws {
        let vm = ConversationViewModel(
            conversationID: UUID(),
            source        : InMemoryConversationSource(),
            workspace     : Isolation.NoopWorkspaceOpening()
        )
        var ran: [String] = []
        vm.onRunTerminalCommand = { ran.append($0.command) }
        let run = { vm.transcript.onRunTerminalCommand?(TerminalCommandSuggestion(label: "Run", command: $0)) }

        let first = UUID()
        vm.openConversation(first)
        await vm.transcript.settle()
        #expect(vm.transcript.shownConversationID == first)
        run("first")

        vm.openConversation(UUID())
        // The rows of the first are still the ones on screen.
        #expect(vm.transcript.shownConversationID == first)
        run("stale")

        await vm.transcript.settle()
        run("second")
        #expect(ran == ["first", "second"])
    }
}
#endif
