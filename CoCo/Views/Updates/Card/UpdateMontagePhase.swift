import Foundation

/// The three things a download goes through on its way to the restart.
nonisolated enum UpdateMontagePhase: Equatable, Sendable {

    static let shield = "lock.shield.fill"

    /// From 0 to 1, or nil while nobody knows how much there is.
    case downloading(Double?)
    case verifying
    case ready(version: String)

    init?(_ state: UpdateState) {
        switch state {
        case .downloading(let progress, _, let total): self = .downloading(total == nil ? nil : progress)
        case .verifying:                               self = .verifying
        case .readyToRestart(let version):             self = .ready(version: version)
        default:                                       return nil
        }
    }

    /// The sign in the middle of the circle, where a download has its number.
    var symbolName: String? {
        switch self {
        case .downloading: nil
        case .verifying:   Self.shield
        case .ready:       "checkmark"
        }
    }
}
