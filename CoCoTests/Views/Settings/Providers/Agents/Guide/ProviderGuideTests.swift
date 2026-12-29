#if os(macOS)
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import CoCo

@Suite("Provider guide")
struct ProviderGuideTests {

    private func guide(
        _ status : ProviderDiscoveryResult.Status,
        provider : ModelProvider = .claudeCode,
        bridge   : ProviderProfile.BridgeKind? = .claudeCLI,
        login    : ProviderDiscoveryResult.LoginStatus = .unknown,
        hint     : String? = "agent login",
        adapterAt: String? = nil,
        version  : String? = nil,
        test     : ProviderTest? = nil,
        testedAt : Date? = nil
    ) -> ProviderGuide {
        let result = ProviderDiscoveryResult(
            provider    : provider,
            bridge      : bridge,
            displayName : provider.title,
            executable  : "agent",
            resolvedPath: nil,
            status      : status,
            loginStatus : login,
            loginHint   : hint
        )
        return ProviderGuide(agent: ProviderAgent(result: result, version: version, adapterPath: adapterAt), test: test, testedAt: testedAt)
    }

    private func states(_ guide: ProviderGuide) -> [ProviderStep.State] {
        guide.steps.map(\.state)
    }

    @Test("One that is found is offered a test, and says it is signed in only after one")
    func ready() {
        let found = guide(.ready)
        #expect(found.action == .test)
        #expect(states(found) == [.done, .current, .upcoming])
        #expect(!found.next.hasPrefix("Connected"))

        let tested = guide(.ready, test: .connected)
        #expect(states(tested) == [.done, .done, .done])
        #expect(tested.next == "Connected and signed in")
        #expect(tested.command == nil)
    }

    @Test("One that is not there gives the command that installs it, and nothing is promised to run it")
    func missing() {
        let missing = guide(.missing)
        #expect(missing.action == .refresh)
        #expect(missing.command == "brew install --cask claude-code")
        #expect(states(missing) == [.current, .upcoming, .upcoming])

        #expect(guide(.missing, adapterAt: "/bin/adapter").action == .useAdapter)
        #expect(guide(.inaccessible).action == .refresh)
        #expect(states(guide(.inaccessible)).first == .attention)
    }

    @Test("When the adapter in use is missing, it is that one that is installed")
    func missingAdapter() {
        let guide = guide(.missing, bridge: .acp)
        #expect(guide.action == .installAdapter)
        #expect(guide.command == "npm install -g @agentclientprotocol/claude-agent-acp")
    }

    @Test("While it is tested that is all it says")
    func checking() {
        let guide = guide(.ready, test: .checking)
        #expect(guide.badge == .checking)
        #expect(guide.next == "Checking connection…")
        #expect(guide.command == nil)
    }

    @Test("Once it answered it tells who did, which version and when")
    func connected() {
        let time  = Date(timeIntervalSince1970: 1_800_000_000)
        let guide = guide(.ready, version: "1.2.3", test: .connected, testedAt: time)
        #expect(guide.badge == .connected)
        #expect(guide.next == "Connected and signed in")
        #expect(guide.detail == "Claude 1.2.3 · \(time.formatted(date: .omitted, time: .shortened))")
        #expect(self.guide(.ready, test: .connected).detail == "Claude")
    }

    @Test("Signing in gives the command for it, when it is known, and says to test again")
    func signIn() {
        for guide in [guide(.ready, login: .required), guide(.ready, test: .signInRequired)] {
            #expect(guide.badge == .signInRequired)
            #expect(guide.next == "Sign in with this command, then test again")
            #expect(guide.command == "agent login")
            #expect(guide.action == .test)
            #expect(states(guide) == [.done, .attention, .upcoming])
        }
        #expect(guide(.ready, login: .required, hint: nil).command == nil)
    }

    @Test("A test that failed says why on one line, with all that was said behind it")
    func failed() {
        let reason = "Error: It broke.\n    at start (/opt/adapter/index.js:1:2)"
        #expect(self.guide(.ready, test: .failed(message: reason)).next == "It broke")
        #expect(self.guide(.ready, test: .failed(message: reason)).output == reason)
        #expect(self.guide(.ready, test: .failed(message: "")).next == "It did not answer")

        let guide = guide(.ready, test: .failed(message: "It broke."))
        #expect(guide.next == "It broke")
        #expect(guide.output == nil)
        #expect(states(guide) == [.done, .failed, .upcoming])
        // It is not known to be about who is signed in.
        #expect(guide.steps[1].title == "Connect")
    }

    @Test("One with no way to start it is set up elsewhere")
    func setUp() {
        let guide = guide(.unsupported, provider: .anthropic, bridge: nil)
        #expect(guide.action == .setUp)
        #expect(guide.steps.isEmpty)
    }

    @Test("Every agent CoCo can start has a command to install it, and no server has")
    func installCommands() {
        for provider in ModelProvider.allCases {
            let command = ProviderInstallCommand.command(for: provider)
            #expect((command != nil) == (ProviderProfile.defaultProfiles[provider] != nil), "\(provider)")
        }
    }

    @Test("Each outcome is told apart by its words, its symbol and its colour")
    func outcomes() {
        let guides = [ProviderTest.connected, .signInRequired, .failed(message: "no")].map { guide(.ready, test: $0) }
        #expect(Set(guides.map(\.next)).count == 3)
        #expect(Set(guides.map(\.badge.symbol)).count == 3)
        #expect(guides.map(\.badge.color) == [.green, .orange, .red])
    }

    @Test("What it says first fits on one line beside its button, whatever it is")
    func oneLine() {
        for provider in ModelProvider.allCases {
            for status in ProviderDiscoveryResult.Status.all {
                for test in [nil, ProviderTest.checking, .connected, .signInRequired, .failed(message: "a\nb")] {
                    let next = guide(status, provider: provider, test: test).next
                    #expect(next.count <= 48 && !next.contains(where: \.isNewline), "\(next)")
                }
            }
        }
    }

    @Test("Only what looks again is a symbol alone, and each action has one")
    func actions() {
        let actions = [ProviderGuide.Action.setUp, .refresh, .test, .installAdapter, .useAdapter]
        #expect(actions.filter(\.isPlain) == [.refresh, .test])
        for action in actions {
            #expect(NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil) != nil, "\(action.symbol)")
        }
    }

    @Test("No words have an em dash")
    func dashes() {
        let guides = ProviderDiscoveryResult.Status.all.flatMap { status in
            [nil, .checking, .connected, .signInRequired].map { guide(status, test: $0) }
        }
        let words = guides.flatMap { [$0.next, $0.detail ?? "", $0.action.title, $0.badge.title] + $0.steps.map(\.title) }
        #expect(words.filter { $0.contains("\u{2014}") }.isEmpty)
    }
}

private extension ProviderDiscoveryResult.Status {

    static let all: [Self] = [.ready, .missing, .inaccessible, .unsupported]
}
#endif
