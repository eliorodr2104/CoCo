#if os(macOS)
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import CoCo

/// Opt-in live verification against a real CLIProxyAPI server.
/// Enabled only when `LIVE_CLIPROXY_URL` is set (e.g. via `TEST_RUNNER_LIVE_CLIPROXY_URL`).
/// Credentials are read from file paths (`LIVE_CLIPROXY_API_KEY_FILE`, `LIVE_CLIPROXY_MGMT_KEY_FILE`)
/// or fallback environment variables and are never printed.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["LIVE_CLIPROXY_URL"] != nil), .serialized)
struct LiveCLIProxyTests {

    private static var env: [String: String] {
        ProcessInfo.processInfo.environment
    }

    private static func endpoint() throws -> CLIProxyEndpoint {
        guard let raw = env["LIVE_CLIPROXY_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            throw CLIProxyEndpoint.Problem.invalid
        }
        return try CLIProxyEndpoint(raw)
    }

    private static func readSecret(fileVar: String, envVar: String) -> String? {
        if let path = env[fileVar]?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty,
           let content = try? String(contentsOfFile: path, encoding: .utf8) {
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        if let value = env[envVar]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
            return value
        }
        return nil
    }

    private static func pickModel(from models: [CLIProxyModel]) -> String? {
        if let explicit = env["LIVE_CLIPROXY_MODEL"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !explicit.isEmpty {
            return explicit
        }
        let preferredTokens = ["mini", "flash", "haiku", "nano"]
        for token in preferredTokens {
            if let match = models.first(where: { $0.id.lowercased().contains(token) }) {
                return match.id
            }
        }
        return models.first?.id
    }

    private static func renderSize<V: View>(_ view: V) -> CGSize {
        let host = NSHostingView(rootView: view.environment(\.cocoTheme, .graphite))
        host.frame = NSRect(x: 0, y: 0, width: 420, height: 360)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize
    }

    @Test("Health check and model discovery succeed and reject invalid API keys")
    func healthAndModelDiscovery() async throws {
        let endpoint = try Self.endpoint()
        let apiKey = Self.readSecret(fileVar: "LIVE_CLIPROXY_API_KEY_FILE", envVar: "LIVE_CLIPROXY_API_KEY")
        let client = CLIProxyClient()

        let invalidRejected: Bool
        do {
            _ = try await client.models(at: endpoint, key: "sk-invalid-coco-check")
            invalidRejected = false
        } catch CLIProxyError.unauthorized {
            invalidRejected = true
        }
        #expect(invalidRejected)

        guard let apiKey else {
            print("LIVE_CLIPROXY: skipped authenticated /v1/models check (no API key supplied)")
            return
        }

        let report = await client.healthCheck(at: endpoint, key: apiKey)
        print("LIVE_CLIPROXY health: isHealthy=\(report.isHealthy) healthz=\(report.healthzReachable) models=\(report.modelsCount.map(String.init) ?? "nil") latencyMs=\(report.latencyMs.map(String.init) ?? "nil")")
        #expect(report.isHealthy)
        #expect(report.healthzReachable)
        #expect((report.modelsCount ?? 0) > 0)

        let models = try await client.models(at: endpoint, key: apiKey)
        #expect(!models.isEmpty)
        let sample = models.prefix(8).map(\.id).joined(separator: ", ")
        print("LIVE_CLIPROXY models (\(models.count)): \(sample)")
    }

    @Test("Direct client completes streaming SSE and non-streaming chat turns without leaking secrets")
    func directStreamingAndNonStreamingChat() async throws {
        let endpoint = try Self.endpoint()
        guard let apiKey = Self.readSecret(fileVar: "LIVE_CLIPROXY_API_KEY_FILE", envVar: "LIVE_CLIPROXY_API_KEY") else {
            print("LIVE_CLIPROXY: skipped chat check (no API key supplied)")
            return
        }
        let discovered = try await CLIProxyClient().models(at: endpoint, key: apiKey)
        let model = try #require(Self.pickModel(from: discovered))
        print("LIVE_CLIPROXY chat model selected: \(model)")

        for prefersStreaming in [true, false] {
            let diagnostics = ProviderDiagnosticsStore()
            let config = CLIProxyDirectLaunchConfig(
                accounts: [
                    CLIProxyDirectLaunchConfig.Account(
                        id             : "live-primary",
                        label          : "Live Primary",
                        baseURLString  : endpoint.baseURL.absoluteString,
                        origin         : endpoint.origin,
                        keyRef         : "live-api-key",
                        isEnabled      : true,
                        weight         : 1,
                        pinnedAuthIndex: nil
                    )
                ],
                routingStrategy      : .sessionAffinity,
                fixedAccountID       : nil,
                prefersStreaming     : prefersStreaming,
                requestTimeoutSeconds: 60,
                maxRetryAttempts     : 1
            )
            let client = CLIProxyDirectClient(
                provider   : .cliProxy,
                config     : config,
                diagnostics: diagnostics,
                secret     : { _ in apiKey }
            )
            try await client.connect()
            let sessionID = try await client.newSession(cwd: FileManager.default.temporaryDirectory.path, mcpServers: [])
            try await client.configureSession(
                sessionID: sessionID,
                selection: ModelSelection(provider: .cliProxy, model: model)
            )

            let collector = Task { () -> (String, Bool, String?) in
                var text = ""
                for await update in client.updates {
                    switch update {
                    case .agentMessageChunk(let sid, let chunk) where sid == sessionID:
                        text.append(chunk)
                    case .turnCompleted(let sid, let reason) where sid == sessionID:
                        return (text, true, reason)
                    default:
                        break
                    }
                }
                return (text, false, nil)
            }

            let stopReason = try await client.prompt(sessionID: sessionID, blocks: [.text("Reply with exactly: OK")])
            let collected = await collector.value
            let usage = await client.lastTurnUsage(for: sessionID)
            let report = await diagnostics.sanitizedReport(for: .cliProxy)
            await client.disconnect()

            let replyPreview = collected.0.trimmingCharacters(in: .whitespacesAndNewlines)
            print("LIVE_CLIPROXY chat (stream=\(prefersStreaming)): stop=\(stopReason) completed=\(collected.1) chars=\(replyPreview.count) preview=\(replyPreview.prefix(40)) usage=(in:\(usage?.inputTokens.map(String.init) ?? "nil"),out:\(usage?.outputTokens.map(String.init) ?? "nil"))")

            #expect(collected.1)
            #expect(!replyPreview.isEmpty)
            #expect(!report.contains(apiKey))
        }
    }

    @Test("Management limits API returns normalized snapshot and renders settings/popover views")
    func liveManagementLimits() async throws {
        let endpoint = try Self.endpoint()
        guard let mgmtKey = Self.readSecret(fileVar: "LIVE_CLIPROXY_MGMT_KEY_FILE", envVar: "LIVE_CLIPROXY_MGMT_KEY") else {
            print("LIVE_CLIPROXY: skipped management limits check (no management key supplied)")
            return
        }

        let diagnostics = ProviderDiagnosticsStore()
        let reader = CLIProxyLimitsReader(diagnostics: diagnostics)
        let snapshot = await reader.fetch(at: endpoint, managementKey: mgmtKey, force: true)
        let report = await diagnostics.sanitizedReport(for: .cliProxy)

        print("LIVE_CLIPROXY limits: version=\(snapshot.managementVersion?.rawValue ?? "nil") serverRouting=\(snapshot.serverRoutingStrategy ?? "nil") authError=\(snapshot.isAuthError) error=\(snapshot.error ?? "nil") total=\(snapshot.summary.totalAccounts) usable=\(snapshot.summary.usableAccounts) rateLimited=\(snapshot.summary.rateLimitedAccounts) exhausted=\(snapshot.summary.quotaExhaustedAccounts) authFailures=\(snapshot.summary.authenticationFailureAccounts) tempUnavailable=\(snapshot.summary.temporarilyUnavailableAccounts) disabled=\(snapshot.summary.disabledAccounts) unknown=\(snapshot.summary.unknownErrorAccounts) waitingReset=\(snapshot.summary.waitingForResetAccounts)")
        for account in snapshot.accounts {
            let availabilityLabel: String = switch account.availability {
            case .available: "available"
            case .unavailable(let reason): "unavailable(\(reason))"
            case .authError(let reason): "authError(\(reason))"
            }
            let routedCount = account.routedModels.map { String($0.count) } ?? "nil"
            print("LIVE_CLIPROXY account: provider=\(account.providerKey) health=\(account.health.category) plan=\(account.plan ?? "nil") windows=\(account.windows.count) metrics=\(account.metrics.count) routedModels=\(routedCount) success=\(account.successCount.map(String.init) ?? "nil") failed=\(account.failedCount.map(String.init) ?? "nil") availability=\(availabilityLabel)")
        }

        #expect(!snapshot.isAuthError)
        #expect(snapshot.managementVersion != nil)
        #expect(snapshot.freshness() == .current)
        #expect(!report.contains(mgmtKey))

        let pooledGroups = CLIProxyPooledLimits.build(from: snapshot.accounts)
        for group in pooledGroups {
            for window in group.windows {
                let leftPct = window.remainingFraction.formatted(.percent.precision(.fractionLength(0)))
                let recovery: String = {
                    guard let delta = window.nextRecoveryDeltaFraction,
                          let resetAt = window.nextRecoveryAt else { return "none" }
                    let pct = delta.formatted(.percent.precision(.fractionLength(0)))
                    let wait = CLIProxyPooledLimits.compactCountdown(until: resetAt, from: .now)
                    return "+\(pct) in \(wait)"
                }()
                print("LIVE_CLIPROXY pooled: provider=\(group.title) window=\(window.title) accounts=\(window.slots.count) remaining=\(leftPct) recovery=\(recovery)")
            }
        }
        #expect(!pooledGroups.isEmpty)

        let state = CLIProxyLimitsLoadState.loaded(snapshot)
        let pooledSize = Self.renderSize(CLIProxyPooledLimitsView(groups: pooledGroups))
        let settingsSize = Self.renderSize(
            CLIProxyLimitsSection(state: state, hasManagementKey: true, isEnabled: true, onRefresh: {})
        )
        let popoverSize = Self.renderSize(
            CLIProxyUsagePopoverSection(
                state           : state,
                routingStrategy : .sessionAffinity,
                hasManagementKey: true,
                modelID         : "",
                onRefresh       : {}
            )
        )
        #expect(pooledSize.width >= 0 && pooledSize.height > 0)
        #expect(settingsSize.width >= 0 && settingsSize.height > 0)
        #expect(popoverSize.width >= 0 && popoverSize.height > 0)
    }

    @Test("Management API rejects invalid key and redacts it from error output")
    func managementAuthRejection() async throws {
        let endpoint = try Self.endpoint()
        let invalidKey = "mgmt-invalid-coco-check"
        let diagnostics = ProviderDiagnosticsStore()
        let reader = CLIProxyLimitsReader(diagnostics: diagnostics)
        let snapshot = await reader.fetch(at: endpoint, managementKey: invalidKey, force: true)
        let errorText = snapshot.error ?? ""
        let report = await diagnostics.sanitizedReport(for: .cliProxy)

        print("LIVE_CLIPROXY mgmtAuthRejection: isAuthError=\(snapshot.isAuthError) error=\(errorText)")
        #expect(snapshot.isAuthError)
        #expect(!errorText.contains(invalidKey))
        #expect(!report.contains(invalidKey))
    }
}
#endif
