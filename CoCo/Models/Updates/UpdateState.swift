import Foundation

/// Where the app stands with its next version.
nonisolated enum UpdateState: Equatable, Sendable {

    case idle
    case checking
    case upToDate
    case available(version: String, notes: [String], size: Int64?)
    /// `progress` goes from 0 to 1, and stays at 0 while nobody knows how much there is.
    case downloading(progress: Double, received: Int64, total: Int64?)
    case verifying
    case readyToRestart(version: String)
    case failed(message: String)
}
