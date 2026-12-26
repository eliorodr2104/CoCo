#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// The welcome tiles without a CLI of their own set up the API profiles of Settings.
@MainActor
struct OnboardingProfilesTests {

    private func makeModel(_ provider: ModelProvider, server: StubServer, keychain: FakeKeychain = FakeKeychain()) -> OnboardingViewModel {
        let model = OnboardingViewModel(services: .isolated(keychain: keychain), stateURL: nil)
        model.selectProvider(provider)
        model.setEndpoint(server.address, for: provider)
        return model
    }

    private func wait(until isTrue: () -> Bool) async {
        for _ in 0 ..< 500 where !isTrue() { try? await Task.sleep(for: .milliseconds(2)) }
    }

    private func isChecked(_ model: OnboardingViewModel, _ provider: ModelProvider) -> Bool {
        ![.idle, .checking].contains(model.handshakeByProvider[provider] ?? .idle)
    }

    @Test("Each tile of the lower row leads to a screen that can be completed, and to chats")
    func tiles() {
        let model = OnboardingViewModel(services: .isolated(), stateURL: nil)
        for provider in OnboardingViewModel.secondaryProviders {
            #expect(OnboardingViewModel.answersInChats(provider), "\(provider)")
            switch OnboardingViewModel.setupMode(for: provider) {
            case .cli:
                #expect(ProviderInstallCommand.command(for: provider) != nil, "\(provider)")
            case .api, .localServer:
                #expect(model.hasValidEndpoint(for: provider), "\(provider)")
                #expect(model.tileState(for: provider) == .notSetUp, "\(provider)")
            }
        }
        #expect(OnboardingViewModel.defaultEndpoint(for: .cliProxy) == "http://localhost:8317")
        #expect(OnboardingViewModel.apiKeyPortalURL(for: .openRouter) != nil)
        // Its key is optional, so there is something to press at once.
        #expect(model.primaryAction(for: .cliProxy) == .verify && model.isPrimaryActionEnabled(for: .cliProxy))
    }

    @Test("The key of OpenRouter goes to its profile, which chats can then use")
    func openRouter() async throws {
        let server   = StubServer(models: ["a", "b"])
        let keychain = FakeKeychain()
        let model    = makeModel(.openRouter, server: server, keychain: keychain)
        let profile  = try #require(model.apiProfile(for: .openRouter))
        #expect(model.primaryAction(for: .openRouter) == .saveKey)

        model.apiKeyDrafts[.openRouter] = "sk-made-up"
        model.saveAPIKey(for: .openRouter)
        await wait { model.hasSavedKey(for: .openRouter) }
        #expect(profile.configuration.isInUse)
        #expect(keychain.contents.values.contains("sk-made-up"))
        #expect(model.tileState(for: .openRouter) == .unverified)
        #expect(model.readyCount == 1)
        #expect(server.requests.isEmpty)
        await wait { model.primaryAction(for: .openRouter) == .verify }

        model.verifyConnection(for: .openRouter)
        await wait { isChecked(model, .openRouter) }
        #expect(model.handshakeByProvider[.openRouter] == .ready(agentName: "2 models"))
        #expect(model.tileState(for: .openRouter) == .verified)
        #expect(model.primaryAction(for: .openRouter) == .done)
        #expect(server.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer sk-made-up")
    }

    @Test("CLIProxyAPI is verified without a key, and with one when the server asks")
    func cliProxy() async throws {
        let server = StubServer(.answer(status: 401))
        let model  = makeModel(.cliProxy, server: server)
        model.verifyConnection(for: .cliProxy)
        await wait { isChecked(model, .cliProxy) }
        #expect(model.handshakeByProvider[.cliProxy] == .failed(message: "The server asks for an API key (HTTP 401)."))

        server.reply(.answer(body: StubServer.list(["a"])))
        model.apiKeyDrafts[.cliProxy] = "made-up"
        model.verifyConnection(for: .cliProxy)
        await wait { isChecked(model, .cliProxy) }
        #expect(model.handshakeByProvider[.cliProxy] == .ready(agentName: "1 model"))
        #expect(model.apiKeyDrafts[.cliProxy] == "")
        #expect(server.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer made-up")
    }

    @Test("A key is not sent to a server it was not given for")
    func otherServer() async {
        let model = makeModel(.openRouter, server: StubServer(models: ["a"]))
        model.apiKeyDrafts[.openRouter] = "made-up"
        model.saveAPIKey(for: .openRouter)
        await wait { model.hasSavedKey(for: .openRouter) }

        let other = StubServer(models: ["b"])
        model.setEndpoint(other.address, for: .openRouter)
        model.verifyConnection(for: .openRouter)
        await wait { isChecked(model, .openRouter) }
        #expect(model.handshakeByProvider[.openRouter] == .needsLogin(message: "Enter the API key for this server."))
        #expect(other.requests.isEmpty)
        #expect(model.primaryAction(for: .openRouter) == .saveKey)
    }

    @Test("An address CoCo does not talk to is told before anything is asked")
    func address() {
        let model = OnboardingViewModel(services: .isolated(), stateURL: nil)
        model.setEndpoint("http://example.com", for: .cliProxy)
        #expect(model.endpointProblem(for: .cliProxy)?.contains("only allowed on this Mac") == true)
        #expect(!model.isPrimaryActionEnabled(for: .cliProxy))
    }
}
#endif
