#if os(macOS)
import AppKit
import Sparkle

/// Sparkle behind `SoftwareUpdating`. It is Sparkle's user driver too, so none of Sparkle's own windows ever show: what
/// it would ask in them waits here for `proceed()` or `cancel()`.
@MainActor
final class UpdateController: NSObject, SoftwareUpdating {

    var onEvent: ((UpdateEvent) -> Void)?

    var lastCheck: Date? { updater?.lastUpdateCheckDate }

    private let bundle : Bundle
    private var updater: SPUUpdater?

    /// Sparkle's question under way: whether to download what it found, or to restart into what is ready.
    private var answer: ((SPUUserUpdateChoice) -> Void)?
    /// Ends the check or the download under way.
    private var stop  : (() -> Void)?

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    /// Without a key there is no updater at all: Sparkle would ask nobody, and could not check what it gets.
    func start() throws(UpdateError) {
        guard updater == nil else { return }
        guard UpdateConfiguration(info: bundle.infoDictionary ?? [:]) != nil else { throw .missingKey }

        let updater = SPUUpdater(hostBundle: bundle, applicationBundle: bundle, userDriver: self, delegate: nil)
        do {
            try updater.start()
        } catch {
            throw .notStarted(error.localizedDescription)
        }
        self.updater = updater
    }

    func check() {
        updater?.checkForUpdates()
    }

    func proceed() {
        reply(.install)
    }

    func cancel() {
        let stop = stop
        self.stop = nil
        stop?()
        reply(.dismiss)
    }

    private func reply(_ choice: SPUUserUpdateChoice) {
        let answer = answer
        self.answer = nil
        answer?(choice)
    }
}

// MARK: - What Sparkle has to say

extension UpdateController: SPUUserDriver {

    /// Never asked: `SUEnableAutomaticChecks` is in the Info.plist. No profile of this Mac is sent in any case.
    func show(
        _ request: SPUUpdatePermissionRequest,
        reply    : @escaping (SUUpdatePermissionResponse) -> Void
    ) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        stop = cancellation
        onEvent?(.checking)
    }

    func showUpdateFound(
        with appcastItem: SUAppcastItem,
        state           : SPUUserUpdateState,
        reply           : @escaping (SPUUserUpdateChoice) -> Void
    ) {
        stop = nil
        let version = appcastItem.displayVersionString
        guard !appcastItem.isInformationOnlyUpdate else {
            reply(.dismiss)
            onEvent?(.failed(message: "CoCo \(version) has to be downloaded from GitHub."))
            return
        }
        answer = reply
        onEvent?(
            .found(
                version: version,
                notes  : appcastItem.itemDescriptionFormat == "plain-text"
                    ? UpdateNotes.lines(of: appcastItem.itemDescription)
                    : [],
                size   : appcastItem.contentLength > 0 ? Int64(clamping: appcastItem.contentLength) : nil
            )
        )
        // Downloaded by a launch that then crashed or was put off: only the restart is left to ask for.
        if state.stage == .installing {
            onEvent?(.ready)
        }
    }

    // The notes are in the feed itself.
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(
        _ error        : any Error,
        acknowledgement: @escaping () -> Void
    ) {
        stop = nil
        // There may be a new version that this Mac is too old, or too new, for.
        let reason = (error as NSError).userInfo[SPUNoUpdateFoundReasonKey] as? Int
        let latest = [SPUNoUpdateFoundReason.onLatestVersion, .onNewerThanLatestVersion].map { Int($0.rawValue) }
        if let reason, !latest.contains(reason) {
            onEvent?(.failed(message: Self.words(for: error)))
        } else {
            onEvent?(.upToDate)
        }
        acknowledgement()
    }

    func showUpdaterError(
        _ error        : any Error,
        acknowledgement: @escaping () -> Void
    ) {
        stop   = nil
        answer = nil
        onEvent?(.failed(message: Self.words(for: error)))
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        stop = cancellation
        onEvent?(.downloadStarted)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        onEvent?(.downloadExpects(Int64(clamping: expectedContentLength)))
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        onEvent?(.downloadReceived(Int64(clamping: length)))
    }

    /// `SUVerifyUpdateBeforeExtraction` has the signature checked here, before anything is opened.
    func showDownloadDidStartExtractingUpdate() {
        stop = nil
        onEvent?(.verifying)
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        answer = reply
        onEvent?(.ready)
    }

    /// Sparkle asks the app to quit, and `AppDelegate` answers as it does to anybody.
    func showInstallingUpdate(
        withApplicationTerminated applicationTerminated: Bool,
        retryTerminatingApplication                    : @escaping () -> Void
    ) {}

    func showUpdateInstalledAndRelaunched(
        _ relaunched   : Bool,
        acknowledgement: @escaping () -> Void
    ) {
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        stop   = nil
        answer = nil
        onEvent?(.ended)
    }

    func showUpdateInFocus() {
        onEvent?(.focus)
    }

    /// Sparkle keeps the reason of a failure one error further down, and what to do about it apart.
    private static func words(for error: any Error) -> String {
        let error = error as NSError
        return [error.localizedDescription, error.localizedRecoverySuggestion]
            .compactMap(\.self)
            .joined(separator: " ")
    }
}
#endif
