#if os(macOS)
import SwiftUI

/// The version there is, how it stands with the next one, and the one thing to do about it.
struct UpdateSettingsRow: View {

    let model: UpdateModel

    @Environment(\.openURL)
    private var openURL

    var body: some View {
        SettingsRow(
            title  : "CoCo \(model.currentVersion)",
            detail : detail,
            item   : .softwareUpdate,
            note   : {
                if case .readyToRestart = model.state, let warning = model.restartWarning {
                    Text(warning)
                        .font(.system(size: 11.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
            },
            control: { control }
        )
    }

    /// Nil before the first check: the card's footer says when that will be.
    private var detail: String? {
        if let problem = model.problem { return problem.message }

        switch model.state {
        case .idle:
            guard let date = model.lastCheck else { return nil }
            return "Last checked \(date.formatted(date: .abbreviated, time: .shortened))."
        case .checking:
            return "Checking for updates…"
        case .upToDate:
            return "You have the latest version."
        case .available(let version, let size):
            return (["CoCo \(version) is available"] + (size.map { [UpdateWording.size($0)] } ?? [])).joined(separator: " · ")
        case .downloading(let progress, let received, let total):
            let share = total == nil ? "" : " \(UpdateWording.percent(progress))"
            return "Downloading\(share) · \(UpdateWording.received(received, of: total))"
        case .verifying:
            return "Verifying signature…"
        case .readyToRestart(let version):
            return "CoCo \(version) is ready. It is installed when you restart or quit."
        case .failed(let message):
            return message
        }
    }

    @ViewBuilder
    private var control: some View {
        if model.problem != nil {
            if let releases = UpdateConfiguration.releases {
                Button("Open Releases") { openURL(releases) }
            }
        } else {
            switch model.state {
            case .idle, .upToDate:
                Button("Check Now") { model.check(showsCard: false) }
            case .checking, .verifying:
                ProgressView().controlSize(.small)
            case .available:
                Button("Update", action: model.update)
            case .downloading:
                Button("Cancel", action: model.cancel)
            case .readyToRestart:
                Button("Restart to Update") {
                    Task { await model.restart() }
                }
                .disabled(model.isRestarting)
            case .failed:
                Button("Try Again") { model.check(showsCard: false) }
            }
        }
    }
}
#endif
