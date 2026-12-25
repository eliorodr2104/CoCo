#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// What an agent is told of a chat it was not in, and what the chat says of it.
@MainActor
struct ConversationHandoffTests {

    private typealias Isolation = ConversationTurnIsolationTests

    private struct Chat {
        let vm     : ConversationViewModel
        let source : InMemoryConversationSource
        let clients: [ModelProvider: Isolation.ScriptedFakeProviderClient]
        let id     : UUID
        let folder : URL

        @MainActor
        func send(_ text: String, to provider: ModelProvider) async {
            vm.composer.selectModel(ModelSelection(provider: provider, model: "m", effort: .medium))
            vm.composer.draft = text
            let sent = await prompts(provider).count
            vm.sendOrQueue()
            #expect(await Isolation().waitUntil { !vm.composer.isAnswering })
            #expect(await prompts(provider).count == sent + 1)
            await source.appendMessage(in: id, authorID: UUID(), text: "re: \(text)")
        }

        func prompts(_ provider: ModelProvider) async -> [String] {
            await clients[provider]?.stats().prompts.map(\.text) ?? []
        }

        func handoffs() async -> [ProviderHandoff] {
            await source.exportState().events[id, default: []].compactMap(\.handoff)
        }
    }

    private func makeChat(
        _ id  : UUID = UUID(),
        source: InMemoryConversationSource = InMemoryConversationSource()
    ) throws -> Chat {
        let providers: [ModelProvider] = [.claudeCode, .codex]
        let clients  = Dictionary(uniqueKeysWithValues: providers.map {
            ($0, Isolation.ScriptedFakeProviderClient(provider: $0, sessionID: "s-\($0.rawValue)", remoteID: "r-\($0.rawValue)"))
        })
        let folder = try Isolation().makeTempDir()
        let vm = ConversationViewModel(
            conversationID: id,
            source        : source,
            workspace     : Isolation.NoopWorkspaceOpening(),
            acpRegistry   : ProviderRegistry(
                profiles     : Dictionary(uniqueKeysWithValues: providers.map {
                    ($0, ProviderProfile(provider: $0, bridge: .acp, executable: $0.rawValue))
                }),
                profileStore : ProviderProfileStore(fileURL: nil),
                mcpStore     : MCPServerStore(fileURL: nil),
                clientFactory: { profile, _, _ in clients[profile.provider]! }
            )
        )
        vm.workingDirectoryProvider = { _ in folder }
        return Chat(vm: vm, source: source, clients: clients, id: id, folder: folder)
    }

    @Test("Each agent that takes a chat over is told what was said, once, and the chat says so before the message")
    func switchingTellsTheHistory() async throws {
        let chat = try makeChat()
        defer { try? FileManager.default.removeItem(at: chat.folder) }

        await chat.send("one", to: .claudeCode)
        await chat.send("two", to: .codex)
        await chat.send("three", to: .codex)
        await chat.send("four", to: .claudeCode)

        let claude = await chat.prompts(.claudeCode)
        let codex  = await chat.prompts(.codex)
        #expect(claude.first == "one")
        #expect(codex.first?.contains("User: one\n\nAssistant: re: one") == true && codex.first?.hasSuffix("two") == true)
        #expect(codex.last == "three")
        #expect(claude.last?.contains("Assistant: re: three") == true)
        #expect(await chat.handoffs().map(\.to) == [.codex, .claudeCode])

        let items = ConversationProjection.project(try await TranscriptWindow.opening(chat.id, around: nil, from: chat.source))
        let index = try #require(items.firstIndex { if case .providerChanged = $0.kind { true } else { false } })
        #expect(items[index + 1].copyText == "two")
        #expect(chat.vm.sessionUsage[chat.id]?.provider == .claudeCode)
        #expect(chat.vm.sessionUsage[chat.id]?.turns == 1)
    }

    @Test("An agent that could not begin took nothing over, and one that does later is announced once")
    func failedSwitchIsNotAnnounced() async throws {
        let chat = try makeChat()
        defer { try? FileManager.default.removeItem(at: chat.folder) }
        await chat.send("one", to: .claudeCode)

        await chat.clients[.codex]?.failNewSessions(with: .notReady("no"))
        var failures = 0
        chat.vm.onTurnFailed = { _ in failures += 1 }
        chat.vm.composer.selectModel(ModelSelection(provider: .codex, model: "m", effort: .medium))
        chat.vm.composer.draft = "two"
        chat.vm.sendOrQueue()
        #expect(await Isolation().waitUntil { failures == 1 })
        #expect(await chat.handoffs().isEmpty)

        // Nor does a project that is not there.
        await chat.clients[.codex]?.failNewSessions(with: nil)
        chat.vm.workingDirectoryProvider = { _ in URL(filePath: "/nowhere/at/all") }
        chat.vm.composer.draft = "three"
        chat.vm.sendOrQueue()
        #expect(await Isolation().waitUntil { failures == 2 })
        #expect(await chat.handoffs().isEmpty)

        let folder = chat.folder
        chat.vm.workingDirectoryProvider = { _ in folder }
        await chat.send("four", to: .codex)
        #expect(await chat.handoffs().map(\.from) == [.claudeCode])
        await chat.send("five", to: .claudeCode)
        #expect(await chat.handoffs().map(\.to) == [.codex, .claudeCode])
    }

    @Test("After a relaunch the same agent is told the history with nothing said in the chat, and another is announced")
    func relaunchTellsTheHistory() async throws {
        let first = try makeChat()
        defer { try? FileManager.default.removeItem(at: first.folder) }
        await first.send("one", to: .codex)

        let again = try makeChat(first.id, source: first.source)
        defer { try? FileManager.default.removeItem(at: again.folder) }
        again.vm.restoreSessionBindings(first.vm.snapshotSessionBindings())
        await again.send("two", to: .codex)
        #expect(await again.prompts(.codex).first?.contains("Assistant: re: one") == true)
        #expect(await again.handoffs().isEmpty)

        let last = try makeChat(first.id, source: first.source)
        defer { try? FileManager.default.removeItem(at: last.folder) }
        last.vm.restoreSessionBindings(again.vm.snapshotSessionBindings())
        await last.send("three", to: .claudeCode)
        #expect(await last.handoffs().map(\.from) == [.codex])
    }
}
#endif
