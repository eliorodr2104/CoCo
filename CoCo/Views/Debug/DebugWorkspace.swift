#if DEBUG && os(macOS)
import Foundation
import Observation

/// What is around the sample chat: its name and branch in the toolbar, its usage, and its changes. All of it is in
/// memory, and goes away with the chat.
@Observable
@MainActor
final class DebugWorkspace {

    /// What the Debug menu can open of it.
    enum Part {
        case usage
        case details(GitSection)
        case changes
    }

    static let project = "Tokens"

    var title = "Drop the expired tokens"

    let git     = DebugGit.summary
    let changes : GitChangesViewModel
    let limits  = DebugSamples.codexLimits()
    let week    : UsageWeek?

    init(root: URL) {
        changes = GitChangesViewModel(service: DebugGit(root: root))
        week    = UsageWeek(days: DebugSamples.usageDays())
        changes.load(directoryURL: root)
        Task { [changes] in
            for _ in 0 ..< 100 where changes.isLoading { try? await Task.sleep(for: .milliseconds(20)) }
            Self.review(changes)
        }
    }

    /// One file looked at, and one of the hunks of another, which is the one shown.
    private static func review(_ changes: GitChangesViewModel) {
        if let first = changes.files.first { changes.toggleReviewed(first) }
        guard let store = changes.files.first(where: { $0.name == "TokenStore.swift" }) else { return }

        changes.select(store)
        changes.toggleReviewed(hunk: 0)
    }

    /// Eleven turns, with the context compacted at the eighth.
    static func usage(provider: ModelProvider, model: String?) -> SessionUsage {
        var usage = SessionUsage(provider: provider, model: model)
        for (turn, context) in [18, 41, 63, 88, 121, 149, 182, 46, 71, 97, 124].enumerated() {
            if turn == 7 { usage.noteCompaction() }
            usage.finishTurn(TurnUsage(
                inputTokens  : 4_200 + turn * 610,
                cachedTokens : context * 820,
                outputTokens : 900 + turn * 140,
                contextTokens: context * 1_000,
                contextWindow: 200_000
            ))
        }
        return usage
    }
}
#endif
