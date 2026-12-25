import Foundation

/// What a `SoftwareUpdating` tells, in the order things happen.
nonisolated enum UpdateEvent: Equatable, Sendable {

    case checking
    case upToDate
    /// `size` is nil when the feed does not say.
    case found(version: String, size: Int64?)
    case downloadStarted
    /// It can be told more than once, and be wrong.
    case downloadExpects(Int64)
    case downloadReceived(Int64)
    /// All of it is here, and its signature is checked before it is opened.
    case verifying
    case ready
    /// Somebody asked for a check while there is already something to show.
    case focus
    case failed(message: String)
    /// Whatever was going on is over, called off or not.
    case ended
}
