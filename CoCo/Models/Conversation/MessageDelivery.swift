import Foundation

/// How far a message has progressed from local draft to completed response.
nonisolated enum MessageDelivery: String, Codable, Sendable, CaseIterable {
    case savedLocally
    case pending
    case sentToBackend
    case responding
    case completed
    case interrupted
}
