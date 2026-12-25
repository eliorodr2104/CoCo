#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// CoCo's own view model, registry, factory and permission bridge with the agents of this Mac: a real account answers.
/// Only when asked for, with the wires to try: `TEST_RUNNER_LIVE=claude,codex,agy` for `xcodebuild`, or `all`.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["LIVE"] != nil), .serialized)
struct LiveChatTests {

    struct Wire: Sendable, CustomTestStringConvertible {
        let name     : String
        let provider : ModelProvider
        let bridge   : ProviderProfile.BridgeKind
        var arguments: [String] = []
        let model    : String
        var testDescription: String { name }
    }

    nonisolated static let wires: [Wire] = {
        let all = [
            Wire(name: "claude", provider: .claudeCode, bridge: .claudeCLI, model: "haiku"),
            Wire(name: "codex", provider: .codex, bridge: .codexCLI, model: "gpt-6-luna"),
            Wire(name: "agy", provider: .antigravity, bridge: .acp, arguments: ["acp"], model: "gemini-4-hydrogen"),
            Wire(name: "claude-agent-acp", provider: .claudeCode, bridge: .acp, model: "haiku"),
            Wire(name: "codex-acp", provider: .codex, bridge: .acp, model: "gpt-6-luna"),
        ]
        let asked = ProcessInfo.processInfo.environment["LIVE"] ?? ""
        return asked == "all" ? all : all.filter { asked.split(separator: ",").map(String.init).contains($0.name) }
    }()

    /// One for all runs, as each agent keeps what it did by folder. `claude purge` takes its part away.
    nonisolated static let folder = FileManager.default.temporaryDirectory.appending(path: "coco-live")

    private struct App {
        let vm      : ConversationViewModel
        let registry: ProviderRegistry
        let bridge  : ProviderPermissionBridge
        let source  : InMemoryConversationSource
    }

    /// The person says yes to whatever is asked, and picks the first answer to a question.
    private func until(_ limit: Double = 90, _ app: App, _ isDone: () async -> Bool) async -> Bool {
        let start = ContinuousClock.now
        while ContinuousClock.now - start < .seconds(limit) {
            if let request = app.bridge.pendingRequest { app.bridge.respond(to: request, optionID: request.options.narrowest(for: .allow)?.optionID) }
            for card in await events(of: app).compactMap(\.interaction) where card.isPending {
                guard case .question(_, _, let options, _, _) = card.kind else { continue }
                app.vm.transcript.onInteractionAction?(.submitQuestion(interactionID: card.id, optionIDs: options.prefix(1).map(\.id), otherText: nil))
            }
            if await isDone() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    private func events(of app: App) async -> [ConversationEvent] {
        await app.source.exportState().events[app.vm.conversationID] ?? []
    }

    /// What the agent told beside its words: commands, modes, cost, notices and what failed.
    private func extras(of app: App) async -> String {
        let composer = app.vm.composer, draft = composer.draft
        composer.draft = "/"
        let commands = composer.commandMenu.matches.map(\.name)
        composer.draft = draft
        let told = await events(of: app).filter { [.notice, .executionFailed, .toolFailed].contains($0.type) }.map { "\($0.type) \($0.summary) \($0.detail ?? "")".prefix(300) }
        let usage = app.vm.sessionUsage[app.vm.conversationID]
        return "\(commands.count) commands \(commands.prefix(6)), modes \(composer.permissionModes?.offered.map(\.id) ?? []) in \(composer.permissionModes?.current ?? "-"), "
            + "context \(String(describing: usage?.context)), cost \(String(describing: usage?.cost)), option errors \(composer.catalogueErrorByProvider), told \(told)"
    }

    private func launch(_ wire: Wire, source: InMemoryConversationSource, id: UUID) -> App {
        let bridge      = ProviderPermissionBridge()
        // The agents keep their own home, also when the tests have another, where CoCo would not find `claude`.
        let home        = ProcessInfo.processInfo.environment["HOME"] ?? "", own = "\(home)/.local/bin/\(wire.name)"
        let executable  = FileManager.default.isExecutableFile(atPath: own) ? own : wire.name
        var environment = ["CFFIXED_USER_HOME": home]
        for key in ["CLAUDE_CODE_EXECUTABLE", "CODEX_PATH"] { environment[key] = ProcessInfo.processInfo.environment[key] }
        let registry = ProviderRegistry(
            profiles         : [wire.provider: ProviderProfile(provider: wire.provider, bridge: wire.bridge, executable: executable, arguments: wire.arguments, environment: environment)],
            permissionHandler: bridge,
            profileStore     : ProviderProfileStore(fileURL: nil),
            mcpStore         : MCPServerStore(fileURL: nil)
        )
        let vm = ConversationViewModel(
            conversationID  : id,
            source          : source,
            workspace       : ConversationTurnIsolationTests.NoopWorkspaceOpening(),
            acpRegistry     : registry,
            permissionBridge: bridge,
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
        )
        vm.takePermissionRequests()
        vm.onLimitsUpdated = { print("LIVE \($0): limits \($1)") }
        vm.workingDirectoryProvider = { _ in Self.folder }
        vm.composer.selectModel(ModelSelection(provider: wire.provider, model: wire.model, effort: .low))
        return App(vm: vm, registry: registry, bridge: bridge, source: source)
    }

    @Test(arguments: LiveChatTests.wires)
    func chat(wire: Wire) async throws {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let source = InMemoryConversationSource(), id = UUID(), clock = ContinuousClock()
        func said() async -> [(mine: Bool, text: String)] { (await source.exportState().messages[id] ?? []).map { ($0.isFromPerson, $0.text) } }
        func log(_ line: String) { print("LIVE \(wire.name): \(line)") }
        func seconds(_ start: ContinuousClock.Instant) -> String { ((clock.now - start) / .seconds(1)).formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "en_US"))) }
        func send(_ text: String, _ app: App) async {
            let before = await said().count, start = clock.now
            app.vm.composer.draft = text
            app.vm.sendOrQueue()
            let first = await until(90, app) { await said().count > before + 1 }
            let words = seconds(start)
            let over  = await until(90, app) { !app.vm.composer.isAnswering }
            log("first words \(first ? words : "-") s, over \(over ? seconds(start) : "-") s: \(await said().dropFirst(before + 1).map(\.text))")
        }

        var app = launch(wire, source: source, id: id)
        await send("The code word is TULIP. Reply with exactly: OK", app)
        await send("Reply with exactly: OK", app)
        #expect(await said().map(\.mine) == [true, false, true, false])
        log(await extras(of: app))

        // Steer
        var before = await said().count
        app.vm.composer.draft = "Run exactly this shell command in the foreground and wait for it: sleep 6 && echo one-done . Then run: sleep 6 && echo two-done . Then say in one short sentence how many commands you ran."
        app.vm.sendOrQueue()
        #expect(await until(60, app) { (await source.exportState().events[id] ?? []).contains { $0.type == .toolStarted && $0.summary.contains("sleep 6") } })
        try await Task.sleep(for: .seconds(1))
        app.vm.composer.draft = "Change of plan: do not start any other command. End your answer with the word PIVOT."
        app.vm.steer()
        let steered   = clock.now
        let wasTaken  = await until(3, app) { app.vm.composer.waitingSteered.isEmpty }
        log("steer: left the strip after \(seconds(steered)) s while it still answers \(app.vm.composer.isAnswering)")
        #expect(wasTaken && app.vm.composer.isAnswering)
        #expect(await until(90, app) { !app.vm.composer.isAnswering })
        log("the chat reads: \(await said().dropFirst(before).map { ($0.mine ? "ME " : "AGENT ") + $0.text.suffix(70) })")
        #expect(await said().last?.text.contains("PIVOT") == true)

        // Send now
        before = await said().count
        app.vm.composer.draft = "Run exactly this shell command in the foreground and wait for it: sleep 47 && echo never"
        app.vm.sendOrQueue()
        #expect(await until(60, app) { (await source.exportState().events[id] ?? []).contains { $0.type == .toolStarted && $0.summary.contains("sleep 47") } })
        app.vm.composer.draft = "What is the code word? Answer with that one word."
        let queued  = try #require(app.vm.composer.enqueueCurrentDraft())
        let pressed = clock.now
        app.vm.sendNow(queued.id)
        #expect(await until(60, app) {
            let now = await said()
            return now.last?.mine == false && now.count >= before + 3
        })
        log("send now: new words after \(seconds(pressed)) s")
        #expect(await until(60, app) { !app.vm.composer.isAnswering })
        #expect(await said().last?.text.contains("TULIP") == true)

        // Another launch: only what CoCo keeps on disk goes over.
        let bindings = app.vm.snapshotSessionBindings()
        log(await extras(of: app))
        await app.registry.disconnectAll()
        app = launch(wire, source: source, id: id)
        app.vm.restoreSessionBindings(bindings)
        await send("Which code word did I tell you? Answer with that one word.", app)
        #expect(await said().last?.text.contains("TULIP") == true)
        #expect(app.vm.snapshotSessionBindings().map(\.sessionID) == bindings.map(\.sessionID))
        log("after a relaunch, same session: \(app.vm.snapshotSessionBindings().map(\.sessionID) == bindings.map(\.sessionID))")
        print("SESSION live-\(wire.name) \(bindings.map(\.sessionID).joined(separator: " "))")
        await app.registry.disconnectAll()
    }

    /// A card for a question, and a session that goes on in each permission mode the agent offers.
    @Test(arguments: LiveChatTests.wires)
    func asksAndChangesModes(wire: Wire) async throws {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let source = InMemoryConversationSource(), id = UUID(), app = launch(wire, source: source, id: id)
        func log(_ line: String) { print("LIVE \(wire.name): \(line)") }
        func send(_ text: String) async -> String {
            let before = await source.exportState().messages[id]?.count ?? 0
            app.vm.composer.draft = text
            app.vm.sendOrQueue()
            #expect(await until(120, app) { !app.vm.composer.isAnswering })
            return await (source.exportState().messages[id] ?? []).dropFirst(before + 1).map(\.text).joined(separator: " | ")
        }

        let answer = await send("If you have a tool that asks the user a multiple-choice question, call it once: question \"Which colour?\", options \"Teal\" and \"Amber\". Then reply with only the colour chosen. Without such a tool reply with only: NO TOOL")
        let cards  = await events(of: app).compactMap(\.interaction).filter { !$0.isPermission }
        log("question: \(cards.map { "\($0.promptText) (\($0.detailText ?? "-")) -> \(String(describing: $0.resolution))" }), said \(answer)")
        if wire.provider != .codex {
            #expect(cards.map(\.promptText) == ["Which colour?"] && answer.contains("Teal"))
        }

        for mode in app.vm.composer.permissionModes?.offered ?? [] where !mode.id.isEmpty {
            app.vm.composer.modelSelection.permissionMode = mode.id
            log("mode \(mode.id): \(await send("Reply with exactly: OK"))")
            #expect(app.vm.composer.catalogueErrorByProvider.isEmpty)
        }
        log(await extras(of: app))
        #expect(await events(of: app).allSatisfy { $0.type != .executionFailed })
        print("SESSION live-\(wire.name) \(app.vm.snapshotSessionBindings().map(\.sessionID).joined(separator: " "))")
        await app.registry.disconnectAll()
    }
}
#endif
