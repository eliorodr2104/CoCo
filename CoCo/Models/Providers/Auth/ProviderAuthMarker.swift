#if os(macOS)
import Foundation

/// The file an agent makes when somebody signs in and takes away when they sign out. It holds a secret: only whether it
/// is there, and when it last changed, is ever looked at.
nonisolated struct ProviderAuthMarker: Sendable, Hashable {

    let provider: ModelProvider
    let url     : URL

    /// The agents that keep their sign-in in a file. The others keep it in the keychain or do not say where: see the
    /// table in `docs/onboarding/ACP_SETUP.md`.
    ///
    /// ponytail: only the places they use by themselves. One moved by a variable such as `CODEX_HOME` is not followed,
    /// and its agent is known by the other events; take the folder from its profile when that is not enough.
    static func known(in home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [ProviderAuthMarker] {
        [
            ProviderAuthMarker(provider: .codex, url: home.appending(path: ".codex/auth.json")),
            ProviderAuthMarker(provider: .openCode, url: home.appending(path: ".local/share/opencode/auth.json")),
            ProviderAuthMarker(provider: .kimi, url: home.appending(path: ".kimi-code/credentials/managed:kimi-code.json")),
            ProviderAuthMarker(provider: .gemini, url: home.appending(path: ".gemini/oauth_creds.json")),
        ]
    }
}
#endif
