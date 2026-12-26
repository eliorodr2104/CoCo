#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// What a failed turn, a file or a terminal says of who is signed in, all the way to the model picker.
extension ShellModelProvidersTests {

    private func composer(of model: ShellModel) -> ComposerViewModel { model.conversation.composer }

    @Test("A failure leaves the chat with its type, its provider and its chat")
    func typedFailure() async {
        let error = Mutex<ProviderError>(.signInRequired(.codex))
        let model = model { error.withLock { $0 } }
        ShellBench.openChat(in: FileManager.default.temporaryDirectory, of: model)
        await model.refreshProviders()

        var failures: [TurnFailure] = []
        let shell = model.conversation.onTurnFailed
        model.conversation.onTurnFailed = { failure in
            failures.append(failure)
            shell?(failure)
        }
        let id = model.conversation.conversationID
        await ask(.codex, in: model)
        #expect(failures == [TurnFailure(conversationID: id, provider: .codex, error: .signInRequired(.codex))])
        #expect(failures.last?.isSignedOut == true)
        #expect(model.signedOutProviders == [.codex])

        error.withLock { $0 = .timeout(method: "session/new") }
        await ask(.claudeCode, in: model)
        #expect(failures.last == TurnFailure(conversationID: id, provider: .claudeCode, error: .timeout(method: "session/new")))
        #expect(model.signedOutProviders == [.codex])
    }

    @Test(
        "A failure in the very words of a sign-in hides nothing when it is of another type",
        arguments: [
            ProviderError.rpcError(code: ProviderError.toolFailure, message: "Sign in to Codex in Terminal, then send your message again."),
            .transportFailed("Sign in to Codex in Terminal, then send your message again."),
            .notReady("Sign in to Codex with its own app, then send your message again."),
            .rpcError(code: ProviderError.authRequired, message: "Sign in to Codex "),
        ]
    )
    func sameWords(error: ProviderError) async throws {
        let model = model { error }
        ShellBench.openChat(in: FileManager.default.temporaryDirectory, of: model)
        await model.refreshProviders()
        await ask(.codex, in: model)
        let events = try await model.source.events(inConversation: model.conversation.conversationID, from: .distantPast, before: .distantFuture, limit: 8)
        #expect(events.last { $0.type == .executionFailed }?.detail?.contains("Sign in to Codex ") == true)
        #expect(model.signedOutProviders.isEmpty)
        #expect(composer(of: model).offeredProviders.contains(.codex))
    }

    @Test("An agent whose file goes is no longer offered, and is again when the file is back")
    func marker() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-marker-\(UUID().uuidString)", directoryHint: .isDirectory)
        let file   = folder.appending(path: "auth.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: file)

        let model = model(watcher: ProviderAuthWatcher(
            markers : [ProviderAuthMarker(provider: .codex, url: file)],
            window  : .milliseconds(20),
            cooldown: .milliseconds(20)
        ))
        await model.refreshProviders()
        #expect(composer(of: model).offeredProviders == [.claudeCode, .codex, .gemini])
        // For the file to be in sight of the watcher.
        try await Task.sleep(for: .milliseconds(250))

        try FileManager.default.removeItem(at: file)
        #expect(await waitUntil { composer(of: model).offeredProviders == [.claudeCode, .gemini] })
        try Data().write(to: file)
        #expect(await waitUntil { composer(of: model).offeredProviders == [.claudeCode, .codex, .gemini] })
    }

    @Test("Once a terminal is put away or its shell ends, an agent that keeps no file is offered again", arguments: [false, true])
    func terminal(isShellOver: Bool) async throws {
        let model = model(watcher: ProviderAuthWatcher(markers: [], window: .milliseconds(20), cooldown: .milliseconds(20))) {
            .signInRequired(.claudeCode)
        }
        ShellBench.openChat(in: FileManager.default.temporaryDirectory, of: model)
        await model.refreshProviders()
        await ask(.claudeCode, in: model)
        #expect(await waitUntil { !composer(of: model).offeredProviders.contains(.claudeCode) })
        try await Task.sleep(for: .milliseconds(100))
        #expect(!composer(of: model).offeredProviders.contains(.claudeCode))

        let scope = model.terminalScope
        await model.terminals.runCommand(
            TerminalCommandSuggestion(label: "Sign in", command: "claude"),
            scope: scope,
            cwd  : FileManager.default.temporaryDirectory
        )
        let session = try #require(model.terminals.cardSession(in: scope) as? StubTerminalSession)
        if isShellOver {
            session.exit(at: .now)
        } else {
            model.terminals.hideCard(in: scope)
        }
        #expect(await waitUntil { composer(of: model).offeredProviders.contains(.claudeCode) })
        await model.terminals.shutdownAll()
    }
}
#endif
