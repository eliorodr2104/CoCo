import Foundation

/// Symbol marker shown under a person's message when delivery needs attention or was steered.
nonisolated enum DeliveryBadge: Sendable, Hashable {

    case notSent
    case steered

    static let unsentGrace: TimeInterval = 1.5

    init?(_ delivery: MessageDelivery) {
        switch delivery {
        case .savedLocally:
            return nil
        case .pending, .sentToBackend, .responding, .completed, .interrupted:
            return nil
        }
    }

    init?(_ delivery: MessageDelivery, savedAt: Date, now: Date) {
        switch delivery {
        case .savedLocally where now.timeIntervalSince(savedAt) >= Self.unsentGrace:
            self = .notSent
        case .savedLocally, .pending, .sentToBackend, .responding, .completed, .interrupted:
            return nil
        }
    }

    init?(_ kind: TranscriptItem.Kind) {
        guard case .personMessage(_, _, let badge?) = kind else { return nil }
        self = badge
    }

    var symbolName: String {
        switch self {
        case .notSent: "clock"
        case .steered: "arrow.turn.down.right"
        }
    }
}
