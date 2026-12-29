#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// The accounts chats that go straight to CLIProxyAPI are shared among, as Settings changes them.
@MainActor
@Suite("CLIProxyAPI accounts")
struct CLIProxyStoreAccountsTests {

    private let keychain = FakeKeychain()

    private func launch(keychain: FakeKeychain? = nil) async throws -> CLIProxyStore {
        let store = CLIProxyStore(
            file    : CLIProxyConfigurationFile(fileURL: nil),
            keychain: (keychain ?? self.keychain).keychain,
            client  : StubServer.client()
        )
        await store.load()
        try store.setBaseURL("https://first.test")
        store.setEnabled(true)
        store.setConnectsDirectly(true)
        return store
    }

    private func others(in store: CLIProxyStore) -> [CLIProxyAccount] {
        store.configuration.effectiveAccounts.filter { $0.id != CLIProxyAccount.primaryID }
    }

    @Test("An account is added with its key, and a second try changes that one")
    func add() async throws {
        let store = try await launch()
        #expect(try await !store.saveAccount(id: "new", label: "Work", baseURLString: "https://second.test", key: "a b"))
        #expect(store.accountError != nil && store.keyError == nil)
        #expect(others(in: store).map(\.label) == ["Work"])

        #expect(try await store.saveAccount(id: "new", label: "Work", baseURLString: "https://second.test", key: " sk-2\n"))
        #expect(store.accountError == nil)
        #expect(others(in: store).count == 1)
        #expect(others(in: store).first?.hasUsableKey == true)
        #expect(Array(keychain.contents.values) == ["sk-2"])
    }

    @Test("A refused address adds and changes nothing")
    func refusedAddress() async throws {
        let store = try await launch()
        await #expect(throws: CLIProxyEndpoint.Problem.self) {
            try await store.saveAccount(id: "new", label: "", baseURLString: "http://example.com", key: "sk")
        }
        #expect(others(in: store).isEmpty && keychain.contents.isEmpty)
    }

    @Test("A key does not follow its account to another server, and is not left behind either")
    func moved() async throws {
        let store = try await launch()
        _ = try await store.saveAccount(id: "a", label: "Work", baseURLString: "https://second.test", key: "sk-2")
        // Another name alone keeps it.
        #expect(try await store.saveAccount(id: "a", label: "Office", baseURLString: "https://second.test", key: ""))
        #expect(others(in: store).first?.label == "Office" && others(in: store).first?.hasUsableKey == true)

        #expect(try await store.saveAccount(id: "a", label: "Office", baseURLString: "https://third.test", key: ""))
        #expect(others(in: store).first?.keyOrigin == nil)
        #expect(keychain.contents.isEmpty)

        #expect(try await store.saveAccount(id: "a", label: "Office", baseURLString: "https://fourth.test", key: "sk-4"))
        #expect(try await store.saveAccount(id: "a", label: "Office", baseURLString: "https://fifth.test", key: "sk-5"))
        #expect(Array(keychain.contents.values) == ["sk-5"])
    }

    @Test("The primary account is the server, and is not changed here")
    func primary() async throws {
        let store = try await launch()
        try store.editAccount(CLIProxyAccount.primaryID, label: "Mine", baseURLString: "https://other.test")
        #expect(store.configuration.baseURLString == "https://first.test")
        #expect(store.configuration.effectiveAccounts.map(\.baseURLString) == ["https://first.test"])
    }

    @Test("Chats are not kept on an account that is turned off")
    func pinnedAccount() async throws {
        let store   = try await launch()
        let account = try store.addAccount(label: "Work", baseURLString: "https://second.test")
        store.setFixedAccountID(account.id)
        store.setAccountEnabled(CLIProxyAccount.primaryID, isEnabled: false)
        #expect(store.configuration.fixedAccountID == account.id)

        store.setAccountEnabled(CLIProxyAccount.primaryID, isEnabled: true)
        store.setAccountEnabled(account.id, isEnabled: false)
        #expect(store.configuration.fixedAccountID == nil)
        #expect(!store.configuration.canChooseRouting)
    }

    @Test("What the Keychain refuses is told where the account is, and forgotten when asked")
    func keychainRefuses() async throws {
        let store = try await launch(keychain: FakeKeychain(allowsSaves: false))
        #expect(try await !store.saveAccount(id: "a", label: "Work", baseURLString: "https://second.test", key: "sk"))
        #expect(store.accountError != nil && store.keyError == nil)
        #expect(others(in: store).first?.hasUsableKey == false)

        store.forgetAccountError()
        #expect(store.accountError == nil)
    }
}
#endif
