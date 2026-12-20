import Foundation

/// Pluggable step turning raw message text into laid-out `PreparedText` off the main thread.
nonisolated protocol MessageContentPipeline: Sendable {
    func prepare(_ text: String, isOnAccent: Bool) -> PreparedText
}
