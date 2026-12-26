#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

struct CLIProxyLimitsReaderTests {

    @Test("Negotiates v8 management API, falls back to v0 on 404, sends auth headers, and preserves unknown providers")
    func v8ToV0FallbackAndUnknownProvider() async throws {
        let paths = Mutex<[String]>([])
        let authHeaders = Mutex<[String]>([])
        let mgmtHeaders = Mutex<[String]>([])
        let server = StubServer { request in
            let path = request.url?.path ?? ""
            paths.withLock { $0.append(path) }
            if let auth = request.value(forHTTPHeaderField: "Authorization") {
                authHeaders.withLock { $0.append(auth) }
            }
            if let key = request.value(forHTTPHeaderField: "X-Management-Key") {
                mgmtHeaders.withLock { $0.append(key) }
            }
            if path == "/v8/management/credentials" {
                return .answer(status: 404)
            }
            if path == "/v0/management/auth-files" {
                let body = """
                {
                  "files": [
                    { "id": "codex-1", "auth_index": "idx-c1", "name": "codex.json", "provider": "codex", "status": "active" },
                    { "id": "kimi-1", "auth_index": "idx-k1", "name": "kimi.json", "provider": "kimi", "status": "active", "success": 5 }
                  ]
                }
                """
                return .answer(body: Data(body.utf8))
            }
            if path == "/v0/management/api-call" {
                let inner = #"{"plan_type":"pro","rate_limit":{"primary_window":{"used_percent":20,"limit_window_seconds":18000}}}"#
                let escaped = String(data: (try? JSONSerialization.data(withJSONObject: ["status_code": 200, "body": inner])) ?? Data(), encoding: .utf8) ?? "{}"
                return .answer(body: Data(escaped.utf8))
            }
            return .answer(status: 404)
        }

        let reader = CLIProxyLimitsReader(session: StubServer.session())
        let snapshot = await reader.fetch(at: try CLIProxyEndpoint(server.address), managementKey: "mgmt-secret-1", force: true)

        #expect(snapshot.managementVersion == .v0)
        #expect(snapshot.accounts.count == 2)
        #expect(snapshot.accounts.contains { $0.providerKey == "codex" && $0.windows.count == 1 })
        #expect(snapshot.accounts.contains {
            if case .unavailable = $0.availability { return $0.providerKey == "kimi" }
            return false
        })
        #expect(paths.withLock { $0.contains("/v8/management/credentials") && $0.contains("/v0/management/auth-files") })
        #expect(authHeaders.withLock { $0.allSatisfy { $0 == "Bearer mgmt-secret-1" } })
        #expect(mgmtHeaders.withLock { $0.allSatisfy { $0 == "mgmt-secret-1" } })
    }

    @Test("Caches recent results for automatic refreshes and retains stale data when a forced refresh fails")
    func throttlingAndStaleCache() async throws {
        let shouldFail = Mutex(false)
        let server = StubServer { request in
            if shouldFail.withLock({ $0 }) {
                return .answer(status: 503, body: Data("down".utf8))
            }
            if request.url?.path == "/v8/management/credentials" {
                return .answer(body: Data(#"{"files":[{"id":"k1","name":"k.json","provider":"kimi","status":"active"}]}"#.utf8))
            }
            return .answer(status: 404)
        }
        let endpoint = try CLIProxyEndpoint(server.address)
        let reader = CLIProxyLimitsReader(session: StubServer.session())
        let t0 = Date(timeIntervalSince1970: 1_750_000_000)

        let first = await reader.fetch(at: endpoint, managementKey: "mgmt-key", force: false, now: t0)
        #expect(first.accounts.count == 1)
        #expect(!first.accounts.contains { $0.isStaleReading })
        let requestsAfterFirst = server.requests.count

        // Automatic fetch within minimumAutomaticInterval returns cached snapshot without network I/O.
        let cached = await reader.fetch(at: endpoint, managementKey: "mgmt-key", force: false, now: t0.addingTimeInterval(60))
        #expect(cached.fetchedAt == first.fetchedAt)
        #expect(server.requests.count == requestsAfterFirst)

        // Forced refresh failure preserves prior accounts as stale instead of wiping them out.
        shouldFail.withLock { $0 = true }
        let stale = await reader.fetch(at: endpoint, managementKey: "mgmt-key", force: true, now: t0.addingTimeInterval(400))
        #expect(stale.accounts.contains { $0.isStaleReading } || stale.error != nil)
        #expect(stale.accounts.count == 1)
        #expect(stale.error != nil)
        if case .stale = stale.freshness(at: t0.addingTimeInterval(400)) {
            // Expected
        } else {
            Issue.record("Expected stale freshness")
        }
    }

    @Test("Authentication failure redacts management key from errors and diagnostics")
    func authFailureRedaction() async throws {
        let secret = "mgmt-ultra-secret-42"
        let diagnostics = ProviderDiagnosticsStore()
        let server = StubServer(.answer(status: 401, body: Data("bad key \(secret)".utf8)))
        let reader = CLIProxyLimitsReader(session: StubServer.session(), diagnostics: diagnostics)

        let snapshot = await reader.fetch(at: try CLIProxyEndpoint(server.address), managementKey: secret, force: true)
        #expect(snapshot.isAuthError)
        #expect(snapshot.accounts.isEmpty)
        #expect(!(snapshot.error ?? "").contains(secret))

        let events = await diagnostics.snapshot(for: .cliProxy)
        let report = await diagnostics.sanitizedReport(for: .cliProxy)
        #expect(!report.contains(secret))
        for event in events {
            #expect(!event.outcome.contains(secret))
            #expect(!event.kind.contains(secret))
        }
    }

    @Test("Redirects are refused for management API calls")
    func redirectRefused() async throws {
        let server = StubServer(.redirect(to: "https://attacker.test/steal"))
        let reader = CLIProxyLimitsReader(session: StubServer.session())
        let snapshot = await reader.fetch(at: try CLIProxyEndpoint(server.address), managementKey: "mgmt-secret", force: true)
        #expect(snapshot.error != nil)
        #expect(snapshot.accounts.isEmpty)
    }

    @Test("CLIProxyStore isolates management key in separate Keychain scope and refuses cross-origin reuse")
    @MainActor
    func storeManagementKeyLifecycle() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-mgmt-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let keychain = FakeKeychain()
        let server = StubServer { request in
            if request.url?.path == "/v8/management/credentials" {
                return .answer(body: Data(#"{"files":[{"id":"a1","name":"a.json","provider":"kimi","status":"active"}]}"#.utf8))
            }
            return .answer(status: 404)
        }
        let store = CLIProxyStore(
            file        : CLIProxyConfigurationFile(fileURL: folder.appending(path: "proxy.json")),
            keychain    : keychain.keychain,
            client      : StubServer.client(),
            limitsReader: CLIProxyLimitsReader(session: StubServer.session())
        )
        await store.load()
        try store.setBaseURL(server.address)
        store.setEnabled(true)
        #expect(await store.saveManagementKey("mgmt-123"))
        #expect(keychain.contents.keys.contains { $0.contains("-mgmt") })
        #expect(store.limitsState.snapshot?.accounts.count == 1)

        // Changing server origin invalidates management key reuse and exposes stranded origin.
        try store.setBaseURL("https://other.test")
        await store.finishWrites()
        #expect(!store.configuration.hasUsableManagementKey)
        #expect(store.configuration.strandedManagementKeyOrigin == server.address + ":443")

        store.stopLimitsPolling()
    }

    @Test("refreshLimits backfills store.configuration.modelIDs from routedModels when modelIDs is nil")
    @MainActor
    func refreshLimitsBackfillsModelIDs() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-mgmt-models-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let keychain = FakeKeychain()
        let server = StubServer { request in
            if request.url?.path == "/v8/management/credentials" {
                return .answer(body: Data(#"{"files":[{"id":"a1","auth_index":"i1","name":"a.json","provider":"kimi","status":"active"}]}"#.utf8))
            }
            if request.url?.path == "/v8/management/credentials/models" {
                return .answer(body: Data(#"{"models":[{"id":"model-b"},{"id":"model-a"}]}"#.utf8))
            }
            return .answer(status: 404)
        }
        let store = CLIProxyStore(
            file        : CLIProxyConfigurationFile(fileURL: folder.appending(path: "proxy.json")),
            keychain    : keychain.keychain,
            client      : StubServer.client(),
            limitsReader: CLIProxyLimitsReader(session: StubServer.session())
        )
        await store.load()
        try store.setBaseURL(server.address)
        store.setEnabled(true)
        #expect(store.configuration.modelIDs == nil)
        #expect(await store.saveManagementKey("mgmt-123"))
        await store.finishWrites()
        #expect(store.configuration.modelIDs == ["model-a", "model-b"])
        store.stopLimitsPolling()
    }
}
#endif
