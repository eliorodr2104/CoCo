#if os(macOS)
import Testing
@testable import CoCo

@Suite("Provider launch draft")
struct ProviderLaunchDraftTests {

    private let profile = ProviderProfile(
        provider: .codex, bridge: .codexCLI, executable: "codex", arguments: ["app-server", " padded "]
    )

    @Test("Opened and closed it changes nothing, whatever the arguments look like")
    func untouched() {
        #expect(!ProviderLaunchDraft(profile).isChanged(from: profile))
    }

    @Test("Each line is an argument, empty ones are none, and the rest of the profile stays")
    func applied() {
        var draft = ProviderLaunchDraft(profile)
        draft.executable = "/opt/codex"
        draft.arguments  = "--config\n\n  a b=c \n"
        #expect(draft.isChanged(from: profile))

        var expected = profile
        expected.executable = "/opt/codex"
        expected.arguments  = ["--config", "a b=c"]
        #expect(draft.applied(to: profile) == expected)
    }

    @Test("Without an executable there is nothing to start", arguments: ["", " \n"])
    func empty(executable: String) {
        var draft = ProviderLaunchDraft(profile)
        #expect(draft.hasExecutable)
        draft.executable = executable
        #expect(!draft.hasExecutable)
    }
}
#endif
