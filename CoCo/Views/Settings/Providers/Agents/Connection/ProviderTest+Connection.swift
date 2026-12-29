#if os(macOS)
import Foundation

nonisolated extension ProviderTest {

    /// Starts the agent and asks whether somebody is signed in. Settings and the onboarding both ask it this way.
    @concurrent
    static func run(
        _ provider      : ModelProvider,
        through registry: ProviderRegistry,
        as id           : UUID = UUID()
    ) async -> ProviderTest {
        do throws(ProviderError) {
            let client = try await registry.connect(provider: provider, for: id)
            // Codex tells as it connects. The others only when a session is opened, which asks nothing of the model.
            if await registry.connectedProfile(for: provider)?.bridge != .codexCLI {
                _ = try await client.newSession(
                    cwd       : FileManager.default.temporaryDirectory.path(percentEncoded: false),
                    mcpServers: []
                )
            }
            await registry.endTurn(id)
            return .connected
        } catch {
            let result = ProviderTest(error: error)
            // Signed out, it only looks again when it is started again.
            if result == .signInRequired {
                await registry.endSignedOutTurn(id)
            } else {
                await registry.endTurn(id)
            }
            return result
        }
    }
}
#endif
