#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct CLIProxyAccountRoutingModelTests {

    @Test("Backward-compatible configuration decoding fills new optional fields with safe defaults")
    func backwardCompatibleDecode() throws {
        let legacyJSON = """
        {
          "isEnabled": true,
          "baseURLString": "https://proxy.example.com/v1",
          "keyOrigin": "https://proxy.example.com:443",
          "runner": "codex"
        }
        """
        let config = try JSONDecoder().decode(CLIProxyConfiguration.self, from: Data(legacyJSON.utf8))
        #expect(config.isEnabled)
        #expect(config.managementKeyOrigin == nil)
        #expect(config.hasUsableManagementKey == false)
        #expect(config.effectiveRoutingStrategy == .sessionAffinity)
        #expect(config.effectivePrefersStreaming == true)
        #expect(config.effectiveTimeoutSeconds == 120)
        #expect(config.effectiveMaxRetries == 2)
        #expect(!config.isDirect)
        #expect(!config.effectiveExportEnvKeyToCLIs)
        #expect(!config.exportsKeyToCLIs)
        #expect(config.effectiveAccounts.count == 1)
        #expect(config.effectiveAccounts.first?.id == CLIProxyAccount.primaryID)
        #expect(config.effectiveAccounts.first?.keyOrigin == "https://proxy.example.com:443")
    }

    @Test("The primary account always has the address and key of the server itself")
    func primaryAccount() {
        var config = CLIProxyConfiguration(isEnabled: true, baseURLString: "https://new.test", keyOrigin: "https://new.test:443")
        config.accounts = [
            CLIProxyAccount(id: CLIProxyAccount.primaryID, label: "Primary", baseURLString: "https://old.test", keyOrigin: "https://old.test:443"),
            CLIProxyAccount(id: "second", label: "Second", baseURLString: "https://second.test"),
        ]
        #expect(config.effectiveAccounts.map(\.baseURLString) == ["https://new.test", "https://second.test"])
        #expect(config.effectiveAccounts.map(\.hasUsableKey) == [true, false])
    }

    @Test("Timeout and retry clamps bound invalid persisted values")
    func boundsClamping() {
        var config = CLIProxyConfiguration()
        config.requestTimeoutSeconds = 0.5
        config.maxRetryAttempts = -3
        #expect(config.effectiveTimeoutSeconds == 5)
        #expect(config.effectiveMaxRetries == 0)

        config.requestTimeoutSeconds = 9_999
        config.maxRetryAttempts = 99
        #expect(config.effectiveTimeoutSeconds == 600)
        #expect(config.effectiveMaxRetries == 5)
    }

    @Test("Endpoint normalization strips /management.html and /v1 and builds health and management URLs")
    func endpointNormalization() throws {
        let endpoint = try CLIProxyEndpoint("https://proxy.example.com/v1/management.html")
        #expect(endpoint.baseURL.absoluteString == "https://proxy.example.com")
        #expect(endpoint.healthURL().absoluteString == "https://proxy.example.com/healthz")
        #expect(
            endpoint.managementURL(version: .v8, path: "credentials").absoluteString
            == "https://proxy.example.com/v8/management/credentials"
        )
        #expect(
            endpoint.managementURL(
                version: .v0,
                path: "auth-files/models",
                queryItems: [URLQueryItem(name: "name", value: "acct-1")]
            ).absoluteString == "https://proxy.example.com/v0/management/auth-files/models?name=acct-1"
        )

        let loopback = try CLIProxyEndpoint("http://127.0.0.1:8317/management.html")
        #expect(loopback.baseURL.absoluteString == "http://127.0.0.1:8317")
        #expect(loopback.healthURL().absoluteString == "http://127.0.0.1:8317/healthz")
    }

    @Test("Invalid non-loopback HTTP, embedded credentials, query strings, and fragments are rejected")
    func invalidEndpoints() {
        let invalid = [
            "http://proxy.example.com",
            "https://user:secret@proxy.example.com",
            "https://proxy.example.com/?key=secret",
            "https://proxy.example.com/#frag",
            "ftp://proxy.example.com",
            ""
        ]
        for raw in invalid {
            #expect(throws: CLIProxyEndpoint.Problem.self) {
                try CLIProxyEndpoint(raw)
            }
        }
    }

    @Test("Error mapping classifies retryability, failover, and all observable account health states")
    func errorMapping() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let retryDate = now.addingTimeInterval(30)

        #expect(CLIProxyError.rateLimited(retryAfter: 5).isRetryable)
        #expect(CLIProxyError.rateLimited(retryAfter: 5).shouldFailover)
        #expect(CLIProxyError.rateLimited(retryAfter: 5).accountHealth(at: now)?.category == .rateLimited)

        #expect(!CLIProxyError.quotaExhausted(resetsAt: retryDate).isRetryable)
        #expect(CLIProxyError.quotaExhausted(resetsAt: retryDate).shouldFailover)
        #expect(CLIProxyError.quotaExhausted(resetsAt: retryDate).accountHealth(at: now)?.category == .quotaExhausted)

        #expect(!CLIProxyError.unauthorized(status: 401, sentKey: true).isRetryable)
        #expect(CLIProxyError.unauthorized(status: 401, sentKey: true).shouldFailover)
        #expect(CLIProxyError.unauthorized(status: 401, sentKey: true).accountHealth(at: now)?.category == .authenticationFailure)

        #expect(CLIProxyError.serviceUnavailable(status: 503, retryAfter: 10).isRetryable)
        #expect(CLIProxyError.serviceUnavailable(status: 503, retryAfter: 10).accountHealth(at: now)?.category == .temporarilyUnavailable)

        #expect(CLIProxyError.timedOut.isRetryable)
        #expect(CLIProxyError.timedOut.shouldFailover)
        #expect(CLIProxyError.timedOut.accountHealth(at: now)?.category == .temporarilyUnavailable)

        #expect(!CLIProxyError.cancelled.isRetryable)
        #expect(!CLIProxyError.cancelled.shouldFailover)
        #expect(CLIProxyError.cancelled.accountHealth(at: now) == nil)

        let unknown = CLIProxyError.http(status: 418)
        #expect(!unknown.isRetryable)
        #expect(!unknown.shouldFailover)
        #expect(unknown.accountHealth(at: now) == nil)
    }

    @Test("All seven CLIProxyAccountHealth states report usability and waiting-for-reset accurately")
    func accountHealthStates() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let future = now.addingTimeInterval(600)
        let past = now.addingTimeInterval(-60)

        #expect(CLIProxyAccountHealth.healthy.isUsable(at: now))
        #expect(!CLIProxyAccountHealth.healthy.isWaitingForReset(at: now))

        #expect(!CLIProxyAccountHealth.rateLimited(retryAfter: future, reason: nil).isUsable(at: now))
        #expect(CLIProxyAccountHealth.rateLimited(retryAfter: future, reason: nil).isWaitingForReset(at: now))
        #expect(CLIProxyAccountHealth.rateLimited(retryAfter: past, reason: nil).isUsable(at: now))

        #expect(!CLIProxyAccountHealth.quotaExhausted(resetsAt: future, reason: nil).isUsable(at: now))
        #expect(CLIProxyAccountHealth.quotaExhausted(resetsAt: future, reason: nil).isWaitingForReset(at: now))
        #expect(CLIProxyAccountHealth.quotaExhausted(resetsAt: past, reason: nil).isUsable(at: now))

        #expect(!CLIProxyAccountHealth.temporarilyUnavailable(retryAfter: future, reason: nil).isUsable(at: now))
        #expect(CLIProxyAccountHealth.temporarilyUnavailable(retryAfter: past, reason: nil).isUsable(at: now))

        #expect(!CLIProxyAccountHealth.authenticationFailure(reason: "401").isUsable(at: now))
        #expect(!CLIProxyAccountHealth.disabled.isUsable(at: now))
        #expect(!CLIProxyAccountHealth.unknownError(reason: "boom").isUsable(at: now))
    }

    @Test("Stranded management key is detected when server origin changes")
    func strandedManagementKey() {
        let config = CLIProxyConfiguration(
            isEnabled: true,
            baseURLString: "https://new.example.com",
            keyOrigin: "https://new.example.com:443",
            managementKeyOrigin: "https://old.example.com:443"
        )
        #expect(!config.hasUsableManagementKey)
        #expect(config.strandedManagementKeyOrigin == "https://old.example.com:443")
    }

    @Test("Retry policy refuses Retry-After delays that exceed maxDelay")
    func boundedRetryAfter() {
        let policy = CLIProxyRetryPolicy(maxRetries: 2, maxDelay: .seconds(5))
        #expect(policy.delay(afterAttempt: 1, retryAfter: 2) == .seconds(2))
        #expect(policy.delay(afterAttempt: 1, retryAfter: 60) == nil)
    }
}
#endif
