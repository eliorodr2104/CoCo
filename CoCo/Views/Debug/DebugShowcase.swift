#if DEBUG && os(macOS)
import Foundation

/// A made-up chat with everything the transcript can show, behind the Debug menu's "Show Sample Chat Showcase".
///
/// It is a conversation model of its own on a store in memory, that no window saves, answered by `DebugAgent`.
enum DebugShowcase {

    /// The checkout this build was made from, so the sample's file links open.
    private static let checkout = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .appending(path: "../../..")
        .standardizedFileURL

    static func makeConversation() -> ConversationViewModel {
        let source = InMemoryConversationSource()
        let bridge = ACPPermissionBridge()
        let model  = ConversationViewModel(
            conversationID  : UUID(),
            source          : source,
            workspace       : SystemWorkspaceOpening(),
            acpRegistry     : ACPProviderRegistry(permissionHandler: bridge) { profile, _, _ in
                DebugAgent(provider: profile.provider)
            },
            permissionBridge: bridge,
            permissionPolicy: ACPPermissionPolicy(storageURL: nil)
        )
        model.transcript.usesExternalScrollPill = true
        model.workingDirectoryProvider          = { _ in checkout }
        Task {
            let sample = await fill(source, in: model.conversationID)
            await model.openSample(sample.interactions, expanding: sample.expandedTools)
        }
        return model
    }

    /// Sends a message `DebugAgent` answers live.
    static func playAnswer(in conversation: ConversationViewModel) {
        conversation.composer.draft = "Is the token store safe with a thousand accounts?"
        conversation.sendOrQueue()
    }

    // MARK: - Contents

    /// Writes the chat to `source`: the cards that can be answered, and the tool lines to open.
    static func fill(
        _ source: InMemoryConversationSource,
        in chat : UUID,
        now     : Date = .now
    ) async -> (interactions: [AgentInteraction], expandedTools: [UUID]) {
        let agent    = UUID()
        var clock    = now.addingTimeInterval(-1_500)
        var expanded : [UUID] = []
        var cards    : [AgentInteraction] = []

        func tick(_ seconds: TimeInterval) -> Date {
            clock += seconds
            return clock
        }
        func event(
            _ type     : ConversationEventType,
            _ summary  : String = "",
            detail     : String? = nil,
            after      : TimeInterval = 1,
            suggestions: [TerminalCommandSuggestion] = []
        ) async -> UUID {
            await source.appendEvent(
                in: chat, authorID: agent, type: type, summary: summary, detail: detail,
                timestamp: tick(after), suggestions: suggestions
            ).id
        }
        func say(_ text: String, asPerson: Bool = false, quotes: [MessageQuote] = []) async -> UUID {
            await source.appendMessage(
                in: chat, authorID: asPerson ? nil : agent, text: text, createdAt: tick(asPerson ? 90 : 2), quotes: quotes
            ).id
        }
        func ask(_ card: AgentInteraction) async {
            cards.append(card)
            _ = await source.appendInteraction(card, in: chat, authorID: agent)
        }

        // A rich answer, after a quoted passage.
        let first = await say("The token store keeps one entry per account and never evicts.")
        _ = await say(
            "Can you make it drop the expired ones?",
            asPerson: true,
            quotes  : [
                MessageQuote(
                    messageID: first,
                    authorID : agent,
                    text     : "The token store keeps one entry per account and never evicts.",
                    note     : "Is that safe with a thousand accounts?"
                ),
            ]
        )
        _ = await event(.executionStarted)
        _ = await event(
            .toolCompleted,
            "Thought: An entry only matters when it is asked for, so dropping it on read is enough and needs no timer. "
                + "The one risk is an account that is never read again, which costs a few bytes."
        )
        _ = await event(.toolStarted, "Read CoCo/Engine/Conversation/AttachmentStore.swift…")
        _ = await event(.toolCompleted, "Read CoCo/Engine/Conversation/AttachmentStore.swift")
        _ = await event(.toolStarted, "Edited CoCo/Views/Shell/ShellView.swift…")
        _ = await event(.toolCompleted, "Edited CoCo/Views/Shell/ShellView.swift", after: 3)
        _ = await say(richAnswer)
        _ = await event(.executionCompleted, after: 0.5)

        // Tools that went well, open, and a permission that was given.
        _ = await say("Run the tests, please.", asPerson: true)
        _ = await event(.executionStarted)
        await ask(
            permission(
                "swift test --filter TokenStoreTests",
                resolution: .approved(optionID: "once", label: "Allow Once"),
                at        : tick(1)
            )
        )
        await expanded.append(event(.toolCompleted, "Searched evictExpired"))
        _ = await event(.toolStarted, "Ran swift test --filter TokenStoreTests…")
        _ = await event(
            .toolCompleted,
            "Ran swift test --filter TokenStoreTests",
            detail: testOutput,
            after : 6.4
        )
        _ = await say("All **14** tests pass. The new one is in [TokenStoreTests.swift](CoCoTests/Engine/Conversation/AttachmentStoreTests.swift:31).")
        _ = await event(.executionCompleted, after: 0.5)

        // Tools that failed, open and closed, and the error that ended the turn.
        _ = await say("Ship it.", asPerson: true)
        _ = await event(.executionStarted)
        _ = await event(.toolFailed, "Error: Edited Package.resolved")
        _ = await say("The lock file is read-only. I will push without touching it.")
        await expanded.append(event(.toolStarted, "Ran git push origin main…"))
        _ = await event(.toolFailed, "Error: git push origin main", detail: pushOutput, after: 2.1)
        _ = await event(
            .executionFailed,
            "Failed",
            detail     : "Could not reach the agent\n\nThe command-line tool is installed but not signed in. "
                + "Sign in from a terminal, then send the message again.",
            suggestions: [
                TerminalCommandSuggestion(
                    label  : "Sign in",
                    command: "npm install -g @openai/codex && codex login --device-auth",
                    note   : "Opens a page in your browser"
                ),
            ]
        )

        // A turn still going: a tool that runs, a question and a permission to give.
        _ = await say("Then clean up the callers.", asPerson: true)
        _ = await event(.executionStarted)
        await ask(answeredQuestion(at: tick(1)))
        _ = await event(.toolCompleted, "Read CoCo/Views/Shell/ShellView.swift")
        _ = await event(.toolStarted, "Ran swift build -c release…")
        // Just asked, so their light comes in as the sample opens.
        await ask(question(at: now))
        await ask(permission("git commit -am \"Drop expired tokens on read\"", at: now.addingTimeInterval(0.1)))
        return (cards, expanded)
    }

    private static func question(at date: Date) -> AgentInteraction {
        AgentInteraction(kind: questionKind, createdAt: date)
    }

    private static func answeredQuestion(at date: Date) -> AgentInteraction {
        AgentInteraction(
            kind       : questionKind,
            resolution : .answered(optionIDs: ["sync"], labels: ["Only the synchronous ones"], otherText: nil),
            isCollapsed: true,
            createdAt  : date,
            resolvedAt : date
        )
    }

    private static let questionKind = AgentInteraction.Kind.question(
        prompt                 : "Which callers should I move to the new API?",
        detail                 : "The old one stays in place until every caller has moved.",
        options                : [
            .init(id: "all", label: "Every caller", detail: "12 files, in one change"),
            .init(id: "sync", label: "Only the synchronous ones", detail: "5 files"),
            .init(id: "none", label: "None for now"),
        ],
        allowsMultipleSelection: false,
        allowsOther            : true
    )

    private static func permission(
        _ command : String,
        resolution: AgentInteraction.Resolution? = nil,
        at date   : Date
    ) -> AgentInteraction {
        AgentInteraction(
            kind: .permission(
                requestID: -1,
                toolKind : .execute,
                toolTitle: command,
                detail   : "Runs in the project's folder.",
                options  : [
                    ACPPermissionOption(optionID: "deny", name: "Deny", kind: .rejectOnce),
                    ACPPermissionOption(optionID: "once", name: "Allow Once", kind: .allowOnce),
                    ACPPermissionOption(optionID: "always", name: "Allow Always", kind: .allowAlways),
                ]
            ),
            resolution : resolution,
            isCollapsed: true,
            createdAt  : date,
            resolvedAt : resolution == nil ? nil : date
        )
    }

    // MARK: - Texts

    private static let richAnswer = """
    ## Expired tokens are dropped on read

    The store now checks the date each time a token is asked for, in \
    [AttachmentStore.swift](CoCo/Engine/Conversation/AttachmentStore.swift:42), and \
    [ShellView.swift](CoCo/Views/Shell/ShellView.swift) no longer keeps a copy of its own. \
    Nothing runs in the background: `token(for:)` does the work.

    ### What changed

    - **One lookup**, instead of a scan at every launch
    - `evictExpired()` is gone, and its timer with it
    - Two callers read the store directly:
      1. the sidebar, once per account
      2. the status banner

    > An account that is never read again keeps its entry. It costs a few bytes until the next launch.

    ```swift CoCo/Engine/TokenStore.swift
    /// The token of `account`, or `nil` once it has expired.
    func token(for account: Account, now: Date = .now) async throws -> Token? {
        guard let token = tokens[account.id] else { return nil }

        if token.expiresAt < now {
            tokens.removeValue(forKey: account.id) // One entry per account, so there is nothing else to clean up here.
            return nil
        }
        return token
    }
    ```

    ---

    ### Check it yourself

    ```bash
    # Only the store, a few seconds
    swift test --filter TokenStoreTests
    git diff --stat "main...HEAD" | tail -n 1
    ```
    """

    nonisolated static let streamedAnswer = """
    Yes. Each account has **one entry**, so a thousand of them take about 200 KB, and \
    [AttachmentStore.swift](CoCo/Engine/Conversation/AttachmentStore.swift:42) reads them by key.

    ### What to watch

    - `token(for:)` stays constant however many there are
    - Writing them to disk grows with the count, once per change

    ```swift
    #expect(store.count == 1_000)
    #expect(try await store.token(for: account) != nil)
    ```

    The tests cover both cases now, so nothing else has to change.
    """

    private static let testOutput = (1 ... 14)
        .map { "✔ Test \($0) passed after 0.00\($0 % 9 + 1) seconds." }
        .joined(separator: "\n") + "\n✔ Test run with 14 tests in 1 suite passed after 0.412 seconds."

    private static let pushOutput = """
    To github.com:sample/tokens.git
     ! [rejected]        main -> main (fetch first)
    error: failed to push some refs to 'github.com:sample/tokens.git'
    """
}
#endif
