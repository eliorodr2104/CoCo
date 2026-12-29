#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct CLIProxyLimitsParserTests {

    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    @Test("Parses v8 credentials and v0 auth-files while preserving unknown providers and fields")
    func parseAuthFiles() throws {
        let payload = """
        {
          "files": [
            {
              "id": "acct-codex-1",
              "auth_index": "idx-1",
              "name": "codex-work.json",
              "provider": "codex",
              "email": "work@example.com",
              "status": "active",
              "success": 42,
              "failed": 2,
              "id_token": { "chatgpt_account_id": "org-123", "plan_type": "pro" },
              "unknown_future_field": { "nested": true }
            },
            {
              "id": "acct-kimi-1",
              "name": "kimi.json",
              "provider": "kimi",
              "status": "active",
              "success": 7,
              "failed": 0
            },
            {
              "id": "acct-disabled",
              "name": "old.json",
              "provider": "claude",
              "disabled": true,
              "status": "disabled"
            }
          ]
        }
        """
        let files = try #require(CLIProxyLimitsParser.parseAuthFiles(from: Data(payload.utf8)))
        #expect(files.count == 3)
        #expect(files[0].provider == "codex")
        #expect(files[0].chatgptPlanType == "pro")
        #expect(files[0].chatgptAccountID == "org-123")
        #expect(files[0].successCount == 42)
        #expect(files[0].failedCount == 2)
        #expect(files[1].provider == "kimi")
        #expect(CLIProxyLimitsParser.mapAuthFileHealth(files[2], now: now) == .disabled)
    }

    @Test("An account that is an API key is not named after it, as older servers write the key itself there")
    func apiKeyAccount() throws {
        let payload = #"{"files":[{"id":"k","name":"key.json","provider":"codex","account_type":"api_key","account":"sk-raw"},{"id":"o","provider":"codex","account_type":"oauth","account":"me@test"}]}"#
        let files   = try #require(CLIProxyLimitsParser.parseAuthFiles(from: Data(payload.utf8)))
        #expect(files.map(\.account) == [nil, "me@test"])
    }

    @Test("Numbers beyond reason are left out instead of crashing")
    func absurdNumbers() throws {
        let codex  = #"{"rate_limit":{"primary_window":{"used_percent":1,"limit_window_seconds":1e300,"reset_at":1e300,"reset_after_seconds":1e300}}}"#
        let window = try #require(CLIProxyLimitsParser.parseCodexUsage(from: codex, receivedAt: now)?.windows.first)
        #expect(window.windowDurationMinutes == 300)
        #expect(window.resetsAt == now.addingTimeInterval(CLIProxyClient.longestWait))
        #expect(CLIProxyLimitsParser.parseDate(.number(1e300)) == nil)
        #expect(CLIProxyLimitsParser.parseDate(.string("1e300")) == nil)
        #expect(CLIProxyPooledLimits.compactCountdown(until: try #require(window.resetsAt), from: now) == "366d")
    }

    @Test("Parses Codex wham/usage with primary, secondary, and per-model windows")
    func parseCodexUsage() throws {
        let body = """
        {
          "plan_type": "pro",
          "rate_limit": {
            "limit_reached": false,
            "primary_window": { "used_percent": 35, "limit_window_seconds": 18000, "reset_at": 1750007200 },
            "secondary_window": { "used_percent": 12, "limit_window_seconds": 604800, "reset_after_seconds": 86400 }
          },
          "additional_rate_limits": [
            {
              "limit_name": "gpt-5-codex",
              "rate_limit": { "primary_window": { "used_percent": 80, "limit_window_seconds": 604800, "reset_at": 1750050000 } }
            }
          ]
        }
        """
        let parsed = try #require(CLIProxyLimitsParser.parseCodexUsage(from: body, receivedAt: now))
        #expect(parsed.plan == "Pro")
        #expect(!parsed.limitReached)
        #expect(parsed.windows.count == 3)
        #expect(parsed.windows[0].kind == .fiveHour)
        #expect(parsed.windows[0].usedFraction == 0.35)
        #expect(parsed.windows[0].resetsAt == Date(timeIntervalSince1970: 1_750_007_200))
        #expect(parsed.windows[1].kind == .weekly)
        #expect(parsed.windows[1].resetsAt == now.addingTimeInterval(86_400))
        #expect(parsed.windows[2].kind == .perModel)
        #expect(parsed.windows[2].modelIDs == ["gpt-5-codex"])
    }

    @Test("Parses Claude oauth/usage with 5-hour, weekly, scoped model, and extra usage credits")
    func parseClaudeUsage() throws {
        let body = """
        {
          "five_hour": { "utilization": 42.5, "resets_at": "2025-06-15T18:00:00Z" },
          "seven_day": { "utilization": 60, "resets_at": "2025-06-20T00:00:00.000Z" },
          "seven_day_sonnet": { "utilization": 25 },
          "limits": [
            { "kind": "weekly_scoped", "percent": 15, "scope": { "model": { "display_name": "Claude Opus 4" } }, "resets_at": "2025-06-20T00:00:00Z" }
          ],
          "extra_usage": { "is_enabled": true, "used_credits": 12.5, "monthly_limit": 50 }
        }
        """
        let parsed = try #require(CLIProxyLimitsParser.parseClaudeUsage(from: body))
        #expect(parsed.plan == "Claude Subscription")
        #expect(parsed.windows.count == 5)
        #expect(parsed.windows[0].usedFraction == 0.425)
        #expect(parsed.windows[2].modelIDs == ["sonnet"])
        #expect(parsed.windows[3].modelIDs == ["Claude Opus 4"])
        #expect(parsed.windows[4].unit == .credits)
        #expect(parsed.windows[4].remainingCount == 37.5)
    }

    @Test("Parses Grok billing usage including omitted zero percent on active period")
    func parseGrokUsage() throws {
        let body = """
        {
          "config": {
            "currentPeriod": {
              "type": "USAGE_PERIOD_TYPE_MONTHLY",
              "start": "2025-06-01T00:00:00Z",
              "end": "2025-07-01T00:00:00Z"
            }
          }
        }
        """
        let windows = try #require(CLIProxyLimitsParser.parseGrokUsage(from: body))
        #expect(windows.count == 1)
        #expect(windows[0].kind == .monthly)
        #expect(windows[0].usedFraction == 0)
        #expect(windows[0].resetsAt != nil)
    }

    @Test("Antigravity Cloud Code handles proto3 omitted zero and suppresses synthetic full-bucket reset times")
    func parseAntigravityQuota() throws {
        let body = """
        {
          "groups": [
            {
              "displayName": "Gemini",
              "buckets": [
                { "window": "5h", "resetTime": "2025-06-15T19:00:00Z" },
                { "window": "weekly", "remainingFraction": 1.0, "resetTime": "2025-06-22T00:00:00Z" }
              ]
            }
          ]
        }
        """
        let windows = try #require(CLIProxyLimitsParser.parseAntigravityQuota(from: body))
        #expect(windows.count == 2)
        // Omitted remainingFraction with resetTime becomes 0 (exhausted) and preserves resetTime.
        #expect(windows[0].remainingFraction == 0)
        #expect(windows[0].usedFraction == 1)
        #expect(windows[0].resetsAt != nil)
        // Full bucket (1.0) suppresses synthetic rolling resetTime.
        #expect(windows[1].remainingFraction == 1)
        #expect(windows[1].resetsAt == nil)
    }

    @Test("Plugin QuotaFetchResponse parses explicit request/token counters and summary metrics")
    func parsePluginQuota() throws {
        let body = """
        {
          "subscription": { "plan": "Team" },
          "groups": [
            {
              "displayName": "API",
              "buckets": [
                { "bucketId": "req-daily", "window": "daily", "remaining_requests": 250, "total_requests": 1000, "reset_time": "2025-06-16T00:00:00Z" },
                { "bucketId": "tok-daily", "window": "daily", "remaining_tokens": 50000, "total_tokens": 200000 }
              ]
            }
          ],
          "summary": [
            { "key": "balance", "label": "Balance", "value": 18.75, "currency": "USD" }
          ]
        }
        """
        let parsed = try #require(CLIProxyLimitsParser.parsePluginQuota(from: body))
        #expect(parsed.plan == "Team")
        #expect(parsed.windows.count == 2)
        #expect(parsed.windows[0].unit == .requests)
        #expect(parsed.windows[0].remainingCount == 250)
        #expect(parsed.windows[0].totalCount == 1000)
        #expect(parsed.windows[1].unit == .tokens)
        #expect(parsed.windows[1].remainingCount == 50_000)
        #expect(parsed.metrics.first?.value == 18.75)
    }

    @Test("Malformed and missing payloads return nil instead of inventing values")
    func malformedPayloads() {
        #expect(CLIProxyLimitsParser.parseAuthFiles(from: Data("not-json".utf8)) == nil)
        #expect(CLIProxyLimitsParser.parseAuthFiles(from: Data("{}".utf8)) == nil)
        #expect(CLIProxyLimitsParser.parseCodexUsage(from: "{}") == nil)
        #expect(CLIProxyLimitsParser.parseClaudeUsage(from: "{}") == nil)
        #expect(CLIProxyLimitsParser.parseGrokUsage(from: "{}") == nil)
        #expect(CLIProxyLimitsParser.parseAntigravityQuota(from: "{}") == nil)
        #expect(CLIProxyLimitsParser.parsePluginQuota(from: "{}") == nil)
    }

    @Test("Summarizer aggregates all seven states, waiting-for-reset, capacity, and explicit totals")
    func aggregation() {
        let soon = now.addingTimeInterval(300)
        let later = now.addingTimeInterval(900)
        let accounts: [CLIProxyAccountLimits] = [
            CLIProxyAccountLimits(
                id: "1", authIndex: "1", providerKey: "codex", displayName: "a1", email: nil, plan: nil, workspaceID: nil,
                health: .healthy, routedModels: nil,
                windows: [
                    CLIProxyQuotaWindow(id: "w1", kind: .fiveHour, label: "5-hour", usedFraction: 0.25, resetsAt: later),
                    CLIProxyQuotaWindow(id: "r1", kind: .daily, label: "Req", remainingCount: 400, totalCount: 1000, unit: .requests),
                ],
                metrics: [], availability: .available, checkedAt: now, lastGoodAt: now,
                nextRetryAfter: nil, successCount: 10, failedCount: 0, isStaleReading: false
            ),
            CLIProxyAccountLimits(
                id: "2", authIndex: "2", providerKey: "codex", displayName: "a2", email: nil, plan: nil, workspaceID: nil,
                health: .rateLimited(retryAfter: soon, reason: "429"), routedModels: nil,
                windows: [
                    CLIProxyQuotaWindow(id: "w1", kind: .fiveHour, label: "5-hour", usedFraction: 1.0, resetsAt: soon),
                    CLIProxyQuotaWindow(id: "r1", kind: .daily, label: "Req", remainingCount: 0, totalCount: 1000, unit: .requests),
                ],
                metrics: [], availability: .available, checkedAt: now, lastGoodAt: now,
                nextRetryAfter: soon, successCount: 5, failedCount: 1, isStaleReading: false
            ),
            CLIProxyAccountLimits(
                id: "3", authIndex: "3", providerKey: "claude", displayName: "a3", email: nil, plan: nil, workspaceID: nil,
                health: .quotaExhausted(resetsAt: later, reason: "quota"), routedModels: nil,
                windows: [], metrics: [], availability: .unavailable(reason: "none"), checkedAt: now, lastGoodAt: nil,
                nextRetryAfter: later, successCount: nil, failedCount: nil, isStaleReading: false
            ),
            CLIProxyAccountLimits(
                id: "4", authIndex: "4", providerKey: "claude", displayName: "a4", email: nil, plan: nil, workspaceID: nil,
                health: .authenticationFailure(reason: "expired"), routedModels: nil,
                windows: [], metrics: [], availability: .authError(reason: "401"), checkedAt: now, lastGoodAt: nil,
                nextRetryAfter: nil, successCount: nil, failedCount: nil, isStaleReading: false
            ),
            CLIProxyAccountLimits(
                id: "5", authIndex: "5", providerKey: "xai", displayName: "a5", email: nil, plan: nil, workspaceID: nil,
                health: .temporarilyUnavailable(retryAfter: soon, reason: "503"), routedModels: nil,
                windows: [], metrics: [], availability: .unavailable(reason: "down"), checkedAt: now, lastGoodAt: nil,
                nextRetryAfter: soon, successCount: nil, failedCount: nil, isStaleReading: false
            ),
            CLIProxyAccountLimits(
                id: "6", authIndex: "6", providerKey: "kimi", displayName: "a6", email: nil, plan: nil, workspaceID: nil,
                health: .disabled, routedModels: nil,
                windows: [], metrics: [], availability: .unavailable(reason: "off"), checkedAt: now, lastGoodAt: nil,
                nextRetryAfter: nil, successCount: nil, failedCount: nil, isStaleReading: false
            ),
            CLIProxyAccountLimits(
                id: "7", authIndex: "7", providerKey: "custom", displayName: "a7", email: nil, plan: nil, workspaceID: nil,
                health: .unknownError(reason: "mystery"), routedModels: nil,
                windows: [], metrics: [], availability: .unavailable(reason: "unknown"), checkedAt: now, lastGoodAt: nil,
                nextRetryAfter: nil, successCount: nil, failedCount: nil, isStaleReading: false
            ),
        ]
        let summary = CLIProxyLimitsParser.summarize(accounts: accounts, at: now)
        #expect(summary.totalAccounts == 7)
        #expect(summary.usableAccounts == 1)
        #expect(summary.rateLimitedAccounts == 1)
        #expect(summary.quotaExhaustedAccounts == 1)
        #expect(summary.authenticationFailureAccounts == 1)
        #expect(summary.temporarilyUnavailableAccounts == 1)
        #expect(summary.disabledAccounts == 1)
        #expect(summary.unknownErrorAccounts == 1)
        #expect(summary.waitingForResetAccounts == 3)
        #expect(summary.earliestResetAt == soon)
        #expect(summary.remainingRequests == 400)
        #expect(summary.totalRequests == 2_000)
        #expect(summary.remainingTokens == nil)
        #expect(summary.totalTokens == nil)
        #expect(summary.availableCapacityFraction == 0.375)
    }
}
#endif
