import Foundation

/// The three things a download goes through on its way to the restart.
nonisolated enum UpdateMontagePhase: Equatable, Sendable {

    case downloading(Double)
    case verifying
    case ready

    var title: String {
        switch self {
        case .downloading: "Downloading"
        case .verifying:   "Verifying signature"
        case .ready:       "Ready"
        }
    }

    init?(_ state: UpdateState) {
        switch state {
        case .downloading(let progress, _, _): self = .downloading(progress)
        case .verifying:                       self = .verifying
        case .readyToRestart:                  self = .ready
        default:                               return nil
        }
    }
}
