#if DEBUG && os(macOS)
import Foundation
import Observation

/// What the Debug menu puts on screen. It lives in memory and in Debug builds alone: the made-up drafts
/// sit in a composer model of their own, which is never captured, sent or saved.
@Observable
@MainActor
final class DebugPreviewState {

    /// Shown from the first launch: a Debug build has rarely enough history of its own.
    var showsSampleUsageDashboard = true

    var isAnswering        = false
    var isAskingPermission = false

    /// Waves set off from the menu so far.
    private(set) var waves = 0

    /// Tools started from the menu so far.
    private(set) var tools = 0

    /// Reflections asked of the sidebar so far.
    private(set) var sheens = 0

    /// A row for the reflection to cross while the sidebar has none of its own.
    private(set) var sampleThread: SidebarThread?

    /// Cards for a new quote asked for so far.
    private(set) var cards = 0

    /// The sample chat on screen in place of the open one, when any.
    private(set) var showcase: ConversationViewModel?

    /// The toolbar, the usage and the changes around it.
    private(set) var workspace: DebugWorkspace?

    /// The part of the sample asked for last. Another each time, for one that was closed since.
    private(set) var request: (id: Int, part: DebugWorkspace.Part)?

    let composer = ComposerViewModel(recipient: "CoCo")

    var showsShowcase: Bool {
        get { showcase != nil }
        set {
            guard newValue != (showcase != nil) else { return }

            workspace = newValue ? DebugWorkspace(root: DebugShowcase.checkout) : nil
            showcase  = newValue ? DebugShowcase.makeConversation() : nil
            request   = nil
        }
    }

    /// Opens a part of the sample, with the sample itself when it is not there.
    func open(_ part: DebugWorkspace.Part) {
        showsShowcase = true
        request       = ((request?.id ?? 0) + 1, part)
    }

    // Read from the sample itself, so closing a strip from its own button unticks the menu.

    var showsQueue: Bool {
        get { !composer.queue.isEmpty }
        set {
            composer.queue = newValue ? DebugSamples.queue : []
        }
    }

    var showsSteer: Bool {
        get { !composer.waitingSteered.isEmpty }
        set {
            composer.waitingSteered = newValue ? DebugSamples.steered : []
        }
    }

    var showsQuote: Bool {
        get { !composer.draftQuotes.isEmpty }
        set { composer.draftQuotes = newValue ? [DebugSamples.quotes[0]] : [] }
    }

    var showsQuotes: Bool {
        get { composer.draftQuotes.count > 1 }
        set { composer.draftQuotes = newValue ? DebugSamples.quotes : [] }
    }

    var showsFailure: Bool {
        get { composer.offeredFailure != nil }
        set { composer.offer(newValue ? DebugSamples.failure() : nil) }
    }

    var showsAttachments: Bool {
        get { !composer.attachments.isEmpty }
        set {
            let samples = newValue ? DebugSamples.attachments() : []
            for sample in samples {
                composer.previews.keep(sample.preview, for: sample.attachment)
            }
            composer.attachments = samples.map(\.attachment)
        }
    }

    /// Everything that can wait at once: a steered message, three queued ones and a quote.
    var showsStackedQueue: Bool {
        get { showsSteer && showsQueue && showsQuote }
        set {
            showsSteer = newValue
            showsQueue = newValue
            showsQuote = newValue
        }
    }

    var hasStrips: Bool {
        showsQueue || showsSteer || showsQuote
    }

    func playAnswer() {
        guard let showcase else { return }

        DebugShowcase.playAnswer(in: showcase)
    }

    func clearStrips() {
        showsStackedQueue = false
    }

    func writeQuote() {
        cards += 1
    }

    func sendWave() {
        waves += 1
    }

    /// The run crosses the light beside Stop, so that is lit first.
    func startTool() {
        isAnswering = true
        tools      += 1
    }

    /// The agent took the sample message in.
    func acceptSteer() {
        _ = composer.takeFirstSteered()
    }

    func flashSheen() {
        sheens += 1
    }

    /// Crosses the first row in sight, of a chat that is not open when there is one. With no row in sight a
    /// made-up one stands in for a few seconds, outside the projects the app saves.
    func flashReply(in sidebar: SidebarViewModel) {
        let threads = SidebarSection.sections(of: sidebar).filter(\.isExpanded).flatMap(\.project.threads)
        if let thread = threads.first(where: { $0.id != sidebar.selectedThreadID }) ?? threads.first {
            sidebar.flashReply(in: thread.id)
            return
        }
        let sample   = DebugSamples.thread
        sampleThread = sample
        Task {
            try? await Task.sleep(for: .seconds(0.3))
            sidebar.flashReply(in: sample.id)
            try? await Task.sleep(for: .seconds(3))
            sampleThread = nil
        }
    }
}
#endif
