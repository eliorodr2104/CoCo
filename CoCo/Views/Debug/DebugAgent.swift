#if DEBUG && os(macOS)
import Foundation

/// Answers a message sent in the sample chat, so it can be watched live: a thought, a word on what it is about to
/// do, two tools, a reply that streams in. It reaches no agent, no network and no disk.
actor DebugAgent: ProviderClientProtocol {

    let provider: ModelProvider
    let updates : AsyncStream<ProviderSessionUpdate>

    private let continuation: AsyncStream<ProviderSessionUpdate>.Continuation
    private var stopped     : Set<String> = []

    init(provider: ModelProvider) {
        self.provider           = provider
        (updates, continuation) = AsyncStream.makeStream()
    }

    func connectionState() -> ProviderConnectionState {
        .ready(agentName: "Sample", capabilities: ProviderCapabilities(loadSession: false))
    }

    func connect() {}

    func disconnect() {
        continuation.finish()
    }

    func newSession(cwd: String, mcpServers: [MCPServerConfig]) -> String {
        UUID().uuidString
    }

    func prompt(sessionID: String, blocks: [ProviderContentBlock]) async throws(ProviderError) -> String {
        stopped.remove(sessionID)
        defer { continuation.yield(.turnCompleted(sessionID: sessionID, stopReason: "end_turn")) }
        var steps: [(after: Double, update: ProviderSessionUpdate)] = [
            (0.9, .agentThoughtChunk(sessionID: sessionID, text: "The store drops expired tokens as they are read.")),
            (0.8, .agentMessageChunk(sessionID: sessionID, text: "I will check the store and run its tests.")),
        ]
        for (kind, title, seconds) in [
            (ProviderToolCallUpdate.Kind.read, "CoCo/Engine/Conversation/AttachmentStore.swift", 1.4),
            (.execute, "swift test --filter TokenStoreTests", 3.2),
        ] {
            for (after, status) in [(0.5, ProviderToolCallUpdate.Status.inProgress), (seconds, .completed)] {
                let call = ProviderToolCallUpdate(toolCallID: title, title: title, kind: kind, status: status, output: status == .completed ? "All tests passed." : nil)
                steps.append((after, .toolCall(sessionID: sessionID, update: call)))
            }
        }
        for (index, word) in DebugShowcase.streamedAnswer.split(separator: " ", omittingEmptySubsequences: false).enumerated() {
            steps.append((
                index == 0 ? 0.7 : 0.045,
                .agentMessageChunk(sessionID: sessionID, text: (index == 0 ? "" : " ") + word)
            ))
        }
        for step in steps {
            try? await Task.sleep(for: .seconds(step.after))
            guard !stopped.contains(sessionID), !Task.isCancelled else { return "cancelled" }

            continuation.yield(step.update)
        }
        try? await Task.sleep(for: .seconds(0.3))
        return "end_turn"
    }

    func cancel(sessionID: String) {
        stopped.insert(sessionID)
    }

    func respondToPermission(requestID: ACPRequestID, optionID: String?) {}
}
#endif
