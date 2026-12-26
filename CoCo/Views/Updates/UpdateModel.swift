#if os(macOS)
import Foundation
import Observation

/// The app's next version, from the first word of it to the restart, and the news of this one after it. Nothing here
/// opens a window or takes the keyboard from a chat: a badge in the toolbar shows that there is something to see.
@Observable
@MainActor
final class UpdateModel {

    private(set) var state = UpdateState.idle

    /// Bytes a second of the download under way; nil while nothing comes in.
    private(set) var downloadSpeed: Int64?

    /// Apart from `state`, which changes with every piece of a download: the window follows only this.
    private(set) var showsBadge = false

    /// The version on its way, once it has a name.
    private(set) var newVersion: String?

    /// Why this copy cannot update itself; nil when it can.
    private(set) var problem: UpdateError?

    /// The restart was asked for, and the window is on its way out.
    private(set) var isRestarting = false

    /// The card under the badge.
    var isCardPresented = false

    /// What this version brought, while it is on screen.
    private(set) var whatsNew: ReleaseHighlights?

    /// This is the first launch of a new version, and the window has not come into focus yet.
    private(set) var isArriving = false

    let currentVersion: String

    var lastCheck: Date? { updater?.lastCheck }

    /// Whether an agent works, or waits for an answer.
    @ObservationIgnored
    var hasRunningTurn: () -> Bool = { false }

    /// Whether the person still wants to restart, told of what it would end.
    @ObservationIgnored
    var confirmsRestart: () -> Bool = { true }

    /// Saves everything and ends the agents, as quitting does.
    @ObservationIgnored
    var prepareToRestart: () async -> Void = {}

    /// Takes the window off the screen, and puts it back if the app stays after all. Nil without a window.
    @ObservationIgnored
    var closeCurtain: (() async -> Void)?
    @ObservationIgnored
    var openCurtain : (() -> Void)?

    private let updater : (any SoftwareUpdating)?
    /// How long the badge says that there is nothing new.
    private let courtesy: Duration
    /// The most a restart takes before the window comes back.
    private let patience: Duration
    /// A download that brings nothing for this long has no speed.
    private let silence : Duration

    @ObservationIgnored
    private var history    = UpdateHistory()
    @ObservationIgnored
    private var historyFile: PreservedJSONFile
    @ObservationIgnored
    private var farewell   : Task<Void, Never>?
    @ObservationIgnored
    private var watch      : Task<Void, Never>?
    @ObservationIgnored
    private var opensCardWhenFound = false
    @ObservationIgnored
    private var speed : DownloadSpeed?
    @ObservationIgnored
    private var hush  : Task<Void, Never>?

    init(
        updater       : (any SoftwareUpdating)? = nil,
        currentVersion: String = UpdateModel.bundleVersion,
        historyURL    : URL? = nil,
        courtesy      : Duration = .seconds(4),
        patience      : Duration = .seconds(20),
        silence       : Duration = .seconds(3)
    ) {
        self.updater        = updater
        self.currentVersion = currentVersion
        self.historyFile    = PreservedJSONFile(url: historyURL)
        self.courtesy       = courtesy
        self.patience       = patience
        self.silence        = silence
        updater?.onEvent = { [weak self] in self?.take($0) }
    }

    nonisolated static var bundleVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    // MARK: Asking

    /// Once the app is up. Without an updater, as in previews and tests, nobody is ever asked for anything.
    func start() {
        guard let updater else { return }

        do throws(UpdateError) {
            try updater.start()
            problem = nil
        } catch {
            problem = error
        }
    }

    /// Looks for a new version, or shows the one there is.
    func check(showsCard: Bool = true) {
        if let problem {
            settle(.failed(message: problem.message))
            isCardPresented = showsCard
            return
        }
        switch state {
        case .idle, .upToDate, .failed:
            opensCardWhenFound = showsCard
            isCardPresented    = false
            updater?.check()
        case .checking:
            break
        case .available, .downloading, .verifying, .readyToRestart:
            isCardPresented = showsCard
        }
    }

    /// Downloads what was found.
    func update() {
        guard case .available = state else { return }

        updater?.proceed()
    }

    /// Puts the card away. The badge stays, and what is ready is installed when the app quits.
    func later() {
        isCardPresented = false
        if case .failed = state { settle(.idle) }
    }

    func cancel() {
        isCardPresented = false
        updater?.cancel()
    }

    /// What the restart would cut short, in one line.
    var restartWarning: String? {
        hasRunningTurn() ? "Stops an agent that is still working" : nil
    }

    /// Saves, takes the window away, and only then lets the updater quit and replace the app.
    func restart() async {
        guard case .readyToRestart = state, !isRestarting, confirmsRestart() else { return }

        isRestarting    = true
        isCardPresented = false
        let saving = Task { await prepareToRestart() }
        await closeCurtain?()
        await saving.value
        guard isRestarting else { return }

        updater?.proceed()
        watch = Task { [patience] in
            try? await Task.sleep(for: patience)
            guard !Task.isCancelled else { return }

            // Still here. A window that never comes back would be worse than a restart that did not work.
            stay()
            settle(.failed(message: "CoCo couldn’t restart. Quit it to finish the update."))
        }
    }

    private func stay() {
        guard isRestarting else { return }

        watch?.cancel()
        isRestarting = false
        openCurtain?()
    }

    // MARK: Hearing back

    private func take(_ event: UpdateEvent) {
        switch event {
        case .checking:
            settle(.checking)
        case .upToDate:
            settle(.upToDate)
        case .found(let version, let size):
            newVersion = version
            settle(.available(version: version, size: size))
            if opensCardWhenFound {
                isCardPresented    = true
                opensCardWhenFound = false
            }
        case .downloadStarted:
            settle(.downloading(progress: 0, received: 0, total: nil))
            speed = DownloadSpeed(at: .now)
        case .downloadExpects(let total):
            guard case .downloading(_, let received, _) = state else { return }
            settle(Self.download(received, of: total > 0 ? total : nil))
        case .downloadReceived(let count):
            guard case .downloading(_, let received, let total) = state else { return }
            settle(Self.download(received + max(count, 0), of: total))
            measure(count)
        case .verifying:
            settle(.verifying)
        case .ready:
            settle(.readyToRestart(version: newVersion ?? ""))
        case .focus:
            isCardPresented = true
        case .failed(let message):
            stay()
            settle(.failed(message: message))
        case .ended:
            stay()
            switch state {
            // Said once Sparkle is done, and still to be read.
            case .upToDate, .failed: break
            default:                 settle(.idle)
            }
        }
    }

    private func measure(_ count: Int64) {
        guard speed?.receive(count, at: .now) == true else { return }

        let rate = speed?.rate.map { Int64($0) }
        downloadSpeed = rate == 0 ? nil : rate
        hush?.cancel()
        hush = Task { [silence] in
            try? await Task.sleep(for: silence)
            if !Task.isCancelled { downloadSpeed = nil }
        }
    }

    /// The feed or the server can be wrong about how much there is: past it the download is at its end, not beyond.
    private static func download(_ received: Int64, of total: Int64?) -> UpdateState {
        .downloading(
            progress: total.map { min(Double(received) / Double($0), 1) } ?? 0,
            received: received,
            total   : total
        )
    }

    private func settle(_ new: UpdateState) {
        guard new != state else { return }

        state = new
        farewell?.cancel()
        if case .downloading = new {} else if speed != nil {
            speed         = nil
            downloadSpeed = nil
            hush?.cancel()
        }
        let shows = new != .idle
        if showsBadge != shows { showsBadge = shows }
        if !shows { isCardPresented = false }
        guard new == .upToDate else { return }

        // `state` stays, for Settings to say it for as long as it is open.
        farewell = Task { [courtesy] in
            try? await Task.sleep(for: courtesy)
            if !Task.isCancelled { showsBadge = false }
        }
    }

    // MARK: After an update

    /// Notes this launch, and has the news ready before the first frame if it is the first one of a new version.
    func noteLaunch(isNewInstall: Bool) {
        let saved = historyFile.read(UpdateHistory.self) ?? UpdateHistory()
        history = saved
        history.noteLaunch(of: currentVersion, isNewInstall: isNewInstall) { ReleaseHighlights.of($0) != nil }
        whatsNew   = history.pendingWhatsNewVersion.flatMap(ReleaseHighlights.of)
        isArriving = whatsNew != nil
        if history != saved { saveHistory() }
    }

    func noteArrival() {
        isArriving = false
    }

    func present(_ news: ReleaseHighlights) {
        whatsNew = news
    }

    func dismissWhatsNew() {
        whatsNew = nil
        guard history.pendingWhatsNewVersion != nil else { return }

        history.pendingWhatsNewVersion = nil
        saveHistory()
    }

    /// If it cannot be saved the news come once more, which is no reason to stop anybody.
    private func saveHistory() {
        try? historyFile.write(history)
    }
}
#endif
