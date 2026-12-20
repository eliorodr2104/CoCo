import Foundation

/// Renders a message as a single run of body text.
nonisolated struct PlainTextContent: MessageContentPipeline {
    init() {}

    func prepare(_ text: String, isOnAccent: Bool) -> PreparedText {
        PreparedText(text, role: isOnAccent ? .bodyOnAccent : .body)
    }
}
