#if DEBUG
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Debug samples")
struct DebugPreviewStateTests {

    @Test("Samples stay in a model of their own: the draft that is saved never holds them")
    func staysApart() {
        let services     = AppServices.makePreviewServices()
        let conversation = ConversationViewModel(
            conversationID  : UUID(),
            source          : InMemoryConversationSource(),
            workspace       : SystemWorkspaceOpening(),
            permissionPolicy: ProviderPermissionPolicy(storageURL: nil)
        )
        let state        = services.debugPreview
        state.showsQueue       = true
        state.showsSteer       = true
        state.showsQuote       = true
        state.showsAttachments = true

        #expect(state.composer !== conversation.composer)
        #expect(state.composer.attachments.count == 4)
        #expect(conversation.snapshotDrafts().values.allSatisfy { $0 == ThreadDraft(modelSelection: $0.modelSelection) })
        #expect(services.usageDigest == nil)

        #expect(state.showsStackedQueue)
        #expect(state.composer.outgoing.count + 1 == 5)
        state.acceptSteer()
        #expect(!state.showsSteer)
        #expect(state.composer.acceptedSteer?.row == 0)
        state.showsQuotes = true
        #expect(state.composer.draftQuotes.count == 3)
        #expect(state.composer.draftQuotes.hasNotes)
        conversation.quoteCard.open(DebugSamples.quote, from: nil, in: state.composer) { nil }
        conversation.quoteCard.save()
        #expect(state.composer.draftQuotes.count == 4)
        #expect(conversation.composer.draftQuotes.isEmpty)
        state.clearStrips()
        #expect(!state.hasStrips)
    }

    @Test("The sample chat is a model of its own, gone when it is hidden")
    func showsShowcase() {
        let state = DebugPreviewState()
        #expect(state.showcase == nil)
        state.showsShowcase = true
        #expect(state.showsShowcase)
        state.showsShowcase = false
        #expect(state.showcase == nil)
    }

    @Test("Any part of the sample brings all of it, with something in each, and nothing stays when it is cleared")
    func opensWorkspace() async throws {
        let state = DebugPreviewState()
        state.open(.changes)
        let sample  = try #require(state.workspace)
        let chat    = try #require(state.showcase)
        let changes = sample.changes
        state.open(.details(.changes))
        #expect(state.workspace === sample && state.request?.id == 2)

        for _ in 0 ..< 200 where changes.reviewedHunks.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(changes.files.count == sample.git.files)
        #expect(changes.reviewedCount == 1)
        let shown = try #require(changes.selected)
        #expect(changes.progress(of: shown)?.of == 3)
        #expect(changes.comparisons.allSatisfy { changes.count(of: $0) != nil })
        let usage = try #require(chat.sessionUsage[chat.conversationID])
        #expect(usage.points.count { $0.wasCompacted } == 1 && usage.points.count == 11)
        #expect(sample.limits != nil && sample.week != nil)

        // Its commits and its worktrees, some of which can not be opened or removed.
        changes.select(.commits)
        for _ in 0 ..< 200 where changes.graph == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect((changes.graph?.rows.count ?? 0) > 6)
        changes.select(.worktrees)
        for _ in 0 ..< 200 where changes.worktreeStates.count < changes.checkouts.count { try await Task.sleep(for: .milliseconds(10)) }
        #expect(changes.checkouts.contains(where: \.isLocked) && changes.worktreeStates.values.contains(.missing))

        state.showsShowcase = false
        #expect(state.workspace == nil && state.request == nil)
    }

    @Test("The sidebar's reflection changes nothing the app saves, and brings a row of its own when there is none")
    func flashesWithoutSaving() {
        let state   = DebugPreviewState()
        let empty   = SidebarViewModel()
        let sidebar = SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID()))
        var saves   = 0
        empty.onStateChanged   = { saves += 1 }
        sidebar.onStateChanged = { saves += 1 }

        state.flashReply(in: sidebar)
        #expect(sidebar.replies == [sidebar.projects[0].threads[1].id: 1])
        #expect(state.sampleThread == nil)

        state.flashReply(in: empty)
        #expect(state.sampleThread != nil)
        #expect(empty.projects.isEmpty)
        #expect(empty.exportSnapshotParts().threads.isEmpty)
        #expect(saves == 0)
    }

    @Test("The sample history fills every block of the dashboard")
    func fillsTheDashboard() throws {
        let digest = try #require(DebugSamples.usageDigest())
        #expect(digest.agents.count == 3)
        #expect(digest.models.count == 3)
        #expect(digest.agents.contains { $0.provider == .codex })
        let limits = try #require(DebugSamples.codexLimits())
        #expect(limits.windows.count == 2)
        #expect(Date.now.timeIntervalSince(limits.readAt) < UsageLimits.maximumAge)
    }
}
#endif
