import Foundation

/// One part of a `NeonSegmentedBar`: whose it is, and what they have left.
nonisolated struct NeonSegment: Identifiable, Hashable, Sendable {

    enum Condition: Hashable, Sendable {
        /// It can be used, and what is left is known.
        case open
        /// Nothing is left until it starts again.
        case spent
        /// Left aside for a while.
        case paused
        /// Its owner has to sign in again.
        case refused
        /// Nothing is known of what is left.
        case unknown
    }

    let id       : String
    let name     : String
    /// As much of the name as tells it from the others, for under the part.
    let label    : String
    let condition: Condition
    /// From 0 to 1; nil when it is not known.
    let left     : Double?
    /// How it stands, in as few words as go under the part.
    let note     : String
    /// The same in full, for VoiceOver and for the line above the bar.
    let words    : String
    /// What to do about it, or how old it is, for the tooltip.
    let help     : String?

    init(
        id       : String,
        name     : String,
        label    : String? = nil,
        condition: Condition,
        left     : Double?,
        note     : String = "",
        words    : String = "",
        help     : String? = nil
    ) {
        self.id        = id
        self.name      = name
        self.label     = label ?? name
        self.condition = condition
        self.left      = left.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        self.note      = note
        self.words     = words
        self.help      = help
    }

    var tooltip: String {
        [name, words, help].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// How much of the part is lit. Only what can be used now is.
    var fill: Double {
        condition == .open ? left ?? 0 : 0
    }

    /// Hatched, so that it is not told by a colour alone.
    var isHatched: Bool {
        switch condition {
        case .paused, .refused, .unknown: true
        case .open, .spent:               false
        }
    }

    /// Nil where there is nothing to warn of and nothing to light.
    var level: NeonLevel? {
        switch condition {
        case .open:            NeonLevel(left: left ?? 0)
        case .spent, .refused: .critical
        case .paused:          .low
        case .unknown:         nil
        }
    }
}
