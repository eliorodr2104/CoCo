#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// When the limits are asked for. A few wrong management keys shut this Mac out of the server for half an hour.
@MainActor
@Suite("When CLIProxyAPI limits are read", .timeLimit(.minutes(1)))
struct CLIProxyStoreLimitsTests {

    private func launch(at server: StubServer) async throws -> CLIProxyStore {
        let store = CLIProxyStore(
            file        : CLIProxyConfigurationFile(fileURL: nil),
            keychain    : FakeKeychain().keychain,
            client      : StubServer.client(),
            limitsReader: CLIProxyLimitsReader(session: StubServer.session())
        )
        await store.load()
        try store.setBaseURL(server.address)
        store.setEnabled(true)
        return store
    }

    /// Knows one account, for whoever has the key `right`.
    private func server() -> StubServer {
        StubServer { request in
            guard request.value(forHTTPHeaderField: "X-Management-Key") == "right" else { return .answer(status: 401) }
            guard request.url?.path == "/v8/management/credentials" else { return .answer(status: 404) }

            return .answer(body: Data(#"{"files":[{"id":"k1","name":"k.json","provider":"kimi","status":"active"}]}"#.utf8))
        }
    }

    private func listings(of server: StubServer) -> Int {
        server.requests.count { $0.url?.path == "/v8/management/credentials" }
    }

    @Test("Without a management key nothing is asked")
    func noKey() async throws {
        let server = server()
        let store  = try await launch(at: server)
        #expect(!store.allowsUnaskedLimits)
        await store.refreshLimitsUnasked()
        await store.refreshLimits(force: true)
        await store.noteAccountTransition()
        store.startLimitsPolling()
        #expect(store.pollingTask == nil && server.requests.isEmpty)
    }

    @Test("After a refusal only the person asks again: no view, account or timer does")
    func refused() async throws {
        let server = server()
        let store  = try await launch(at: server)
        await store.saveManagementKey("wrong")
        #expect(store.limitsState.cause == .unauthorized(status: 401, sentKey: true))
        #expect(!store.allowsUnaskedLimits)

        for _ in 0..<5 {
            await store.refreshLimitsUnasked()
            await store.noteAccountTransition(at: .distantFuture)
            store.startLimitsPolling()
        }
        #expect(store.pollingTask == nil)
        #expect(server.requests.count == 1)

        await store.refreshLimits(force: true)
        #expect(server.requests.count == 2)
        #expect(!store.allowsUnaskedLimits)

        // A new key starts over.
        await store.saveManagementKey("right")
        #expect(store.limitsState.snapshot?.accounts.count == 1)
        #expect(store.allowsUnaskedLimits)
        store.startLimitsPolling()
        #expect(store.pollingTask != nil)
        store.stopLimitsPolling()
    }

    @Test("While the person asks again with a refused key, nothing joins in")
    func refusedWhileLoading() async throws {
        let server = StubServer(.answer(status: 401))
        let store  = try await launch(at: server)
        await store.saveManagementKey("wrong")

        server.reply(.silence)
        let again = Task { await store.refreshLimits(force: true) }
        while !store.limitsState.isLoading { await Task.yield() }
        #expect(!store.allowsUnaskedLimits)
        store.startLimitsPolling()
        #expect(store.pollingTask == nil)
        again.cancel()
    }

    @Test("A view that opens is content with limits that were just read")
    func recent() async throws {
        let server = server()
        let store  = try await launch(at: server)
        await store.saveManagementKey("right")
        await store.refreshLimitsUnasked()
        await store.refreshLimitsUnasked()
        #expect(listings(of: server) == 1)
    }

    @Test("An account that begins to fail makes limits that were read old, at most every half a minute")
    func transition() async throws {
        let server = server()
        let store  = try await launch(at: server)
        // Nobody has looked at them yet.
        await store.noteAccountTransition()
        #expect(server.requests.isEmpty)

        await store.saveManagementKey("right")
        await store.noteAccountTransition()
        #expect(listings(of: server) == 1)
        await store.noteAccountTransition(at: .now.addingTimeInterval(CLIProxyStore.shortestLimitsAge + 1))
        #expect(listings(of: server) == 2)
    }

    @Test("A view that opens during a refresh gets its answer, and not the one before")
    func joinsRefresh() async throws {
        let isSlow = Mutex(false)
        let server = StubServer { request in
            guard request.url?.path == "/v8/management/credentials" else { return .answer(status: 404) }
            guard isSlow.withLock({ $0 }) else { return .answer(body: Data(#"{"files":[]}"#.utf8)) }

            Thread.sleep(forTimeInterval: 0.3)
            return .answer(body: Data(#"{"files":[{"id":"k1","name":"k.json","provider":"kimi","status":"active"}]}"#.utf8))
        }
        let reader   = CLIProxyLimitsReader(session: StubServer.session())
        let endpoint = try CLIProxyEndpoint(server.address)
        #expect(await reader.fetch(at: endpoint, managementKey: "right").accounts.isEmpty)

        isSlow.withLock { $0 = true }
        let refresh = Task { await reader.fetch(at: endpoint, managementKey: "right", force: true) }
        while listings(of: server) < 2 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(await reader.fetch(at: endpoint, managementKey: "right").accounts.count == 1)
        #expect(await refresh.value.accounts.count == 1)
        #expect(listings(of: server) == 2)
    }

    @Test("Codes and causes are kept apart from the words, for each kind of failure", arguments: [401, 403, 404, 500])
    func causes(status: Int) async throws {
        let server = StubServer(.answer(status: status))
        let store  = try await launch(at: server)
        await store.saveManagementKey("key")
        // Only where the first of its two addresses is not there is the other tried.
        #expect(server.requests.count == (status == 404 ? 2 : 1))
        #expect(store.limitsState.cause != nil)
        #expect(store.limitsState.isAuthError == [401, 403].contains(status))
        #expect(PoolIssue(configuration: store.configuration, state: store.limitsState)?.fix != nil)
    }
}
#endif
