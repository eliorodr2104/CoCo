import Foundation

/// How a turn of the agent's ended, and how long it took when both its ends are known.
nonisolated struct TurnStatus: Sendable, Hashable {

    let ending  : TranscriptItem.TurnEnding
    let duration: TimeInterval?

    /// `Finished · 2m 05s`, or only `Finished`: a time that is not known is not made up.
    var label: String {
        let word = switch ending {
        case .completed: "Finished"
        case .stopped:   "Stopped"
        case .failed:    "Failed"
        }
        return duration.map { "\(word) · \(TranscriptWording.duration($0))" } ?? word
    }
}
