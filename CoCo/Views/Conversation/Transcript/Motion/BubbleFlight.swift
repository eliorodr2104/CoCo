#if os(macOS)
import Foundation

/// Coordinate space and timing constants for message and quote animations.
nonisolated enum BubbleFlight {
    static let space = "conversationFlight"
    static let flightDuration: Double = 0.42
    static let crossFade: Double = 0.14
}
#endif
