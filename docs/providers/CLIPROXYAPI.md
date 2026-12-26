# CLIProxyAPI Integration

CoCo supports **CLIProxyAPI** as a first-class provider using the same `ProviderClientProtocol` abstraction as its ACP, Claude Code, and Codex bridges.

## What CLIProxyAPI Support Provides

- **Direct OpenAI-compatible backend (`APIRunner.direct`, `ProviderProfile.BridgeKind.openAICompatible`)**: connects directly to `/v1/chat/completions` and `/v1/models` via `CLIProxyDirectClient` without spawning a local Claude or Codex CLI binary. Existing `.claude` and `.codex` runner modes continue to work unchanged.
- **Streaming and non-streaming chat**: incremental byte-buffered SSE streaming (`CLIProxySSEParser`) supporting split UTF-8, `reasoning_content`/`reasoning` deltas, finish reasons, inline stream errors, and `prompt_tokens`/`cached_tokens`/`completion_tokens` usage, plus non-streaming JSON responses.
- **Multi-account credential pool & routing**: configurable accounts with origin-bound Keychain secrets and four routing strategies (`firstAvailable`, `roundRobin`, `sessionAffinity`, `fixed`).
- **Health tracking & safe failover**: tracks all seven account states (`healthy`, `temporarilyUnavailable`, `authenticationFailure`, `quotaExhausted`, `rateLimited`, `disabled`, `unknownError`), applies bounded exponential backoff retries only **before** any output is emitted, and sends `X-Session-ID` and `X-Session-Affinity` headers for session affinity.
- **Health check endpoint**: checks `GET /healthz` and `GET /v1/models` with round-trip latency reporting.
- **Direct account limits & usage view**: queries CLIProxyAPI's management API (`v8` preferred, automatic `v0` fallback on `404`/`405`) rather than estimating quotas from local turn counts.
- **Redacted diagnostics**: logs metadata-only diagnostic events with `withheldContent: true` and redacts secrets from errors and notices.

## Configuration

Configure CLIProxyAPI in **Settings → Providers → CLIProxyAPI**:

1. **Base URL**: Enter your server URL (for example `http://127.0.0.1:8317` or `https://proxy.example.com`). Trailing slashes, `/v1`, and `/management.html` are normalized automatically.
2. **Runner**: Choose **Direct API** (recommended for CLIProxyAPI native routing, failover, and streaming), **Claude Code**, or **Codex**.
3. **API Key** (optional): Stored in the macOS Keychain bound to `scheme://host:port` under the `cli-proxy` scope. Changing the server origin prevents sending the previous key to the new host.
4. **Management Key** (optional): Stored separately in the macOS Keychain under the `cli-proxy-mgmt` scope. Without a management key, CoCo makes no management API requests on launch or during connection tests.
5. **Routing & Pool Accounts**: Pick a routing strategy (`Session affinity`, `Round robin`, `First available`, or `Fixed account`) and optionally add pool accounts with per-account URLs and Keychain keys.
6. **Advanced**: Configure streaming preference (default on), request timeout (default `120 s`, clamped `5–600 s`), and max retries (default `2`, clamped `0–5`).

See [`.env.example`](../../.env.example) for example environment variables used when running manual local verification scripts. CoCo itself reads secrets from Keychain rather than `.env` files.

### Example persisted configuration shape

```json
{
  "isEnabled": true,
  "baseURLString": "http://127.0.0.1:8317",
  "keyOrigin": "http://127.0.0.1:8317",
  "managementKeyOrigin": "http://127.0.0.1:8317",
  "runner": "direct",
  "routingStrategy": "sessionAffinity",
  "prefersStreaming": true,
  "requestTimeoutSeconds": 120,
  "maxRetryAttempts": 2
}
```

All fields introduced for direct routing and limits are optional with safe defaults, preserving compatibility with earlier saved configurations.

## Account Routing & Failover

`CLIProxyAccountRouter` orders enabled accounts and enforces these strategies:

| Strategy | Behavior |
| --- | --- |
| `sessionAffinity` *(default)* | Pins each session to its last successful account, failing over in round-robin order if that account becomes unhealthy or exhausted. |
| `roundRobin` | Rotates across usable accounts using a stable account-ID cursor. |
| `firstAvailable` | Picks the first usable account in configured order. |
| `fixed` | Pins requests to `fixedAccountID` and never silently fails over to another account. |

### Safety guarantees

- **No duplicate output retries**: once any text or reasoning delta has been emitted to the chat transcript, CoCo never retries or fails over that turn.
- **Bounded retries**: transient errors (`429` rate limits, `503`/`502`/`504` temporary failures, timeouts) retry with exponential backoff capped by `maxDelay` and `maxRetryAttempts` (respecting `Retry-After` only when it fits within `maxDelay`).
- **Automatic recovery**: `rateLimited`, `quotaExhausted`, and `temporarilyUnavailable` states return to `healthy` automatically once their reset/retry timestamp passes.

## Limits & Usage

CoCo retrieves account limits directly from CLIProxyAPI's management API using both `Authorization: Bearer <key>` and `X-Management-Key: <key>` headers:

- **Preferred `v8` endpoints**: `GET /v8/management/credentials`, `GET /v8/management/credentials/models?name=<id>`, `POST /v8/management/requests/api-call`, `POST /v8/management/plugins/:id/quota`.
- **Fallback `v0` endpoints** (negotiated automatically on `404`/`405` and cached per origin): `GET /v0/management/auth-files`, `GET /v0/management/auth-files/models?name=<id>`, `POST /v0/management/api-call`, `POST /v0/management/quota/fetch`, `GET /v0/management/routing/strategy`.
- **Upstream quota probes via `api-call` (`$TOKEN$`)**:
  - `codex`: `GET https://chatgpt.com/backend-api/wham/usage`
  - `claude`: `GET https://api.anthropic.com/api/oauth/usage`
  - `xai`: `GET https://cli-chat-proxy.grok.com/v1/billing?format=credits`
  - `antigravity` / `gemini` / `gemini-cli`: plugin quota when `supports_quota == true`, otherwise `POST https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary` (handles proto3 omitted zero `remainingFraction` and suppresses synthetic rolling `resetTime` on untouched 100% buckets).
- **Unknown providers are preserved**: accounts from providers without a built-in probe (for example `kimi` or custom plugins) remain visible with their real health, cooldown, success/failed counts, and an explicit `.unavailable` limits state.

### Available vs unavailable fields

- **Available from CLIProxyAPI itself**: credential ID/name/provider, health/disabled/unavailable flags, `requires_sign_in`, `quota_blocked`, `next_retry_after`, passive `quota.signals` / `model_quotas`, `success` / `failed` counts, routed model lists, and server routing strategy (on `v0`).
- **Available via upstream OAuth probes**: rolling utilization percentages (5-hour, daily, weekly, monthly, and per-model windows) and reset timestamps; extra-usage credits on Claude when enabled.
- **Available via plugin `QuotaFetchResponse`**: explicit `remaining_requests`, `total_requests`, `remaining_tokens`, `total_tokens`, and summary metrics.
- **Unavailable (shown as unknown/unavailable, never fabricated)**: raw request/token quota caps for Codex, Claude, Grok, and Antigravity OAuth endpoints, which do not report absolute request or token totals.

### Refresh cadence & caching

- **Automatic polling**: every **5 minutes** while CLIProxyAPI is enabled and has a usable management key (started after launch restoration and stopped on quit or disable).
- **Event-driven refreshes**: non-blocking refresh after completed CLIProxyAPI turns, account health transitions, saving/moving a management key, and opening the toolbar usage popover (subject to the 5-minute automatic throttle unless forced).
- **Staleness & caching**: in-flight refreshes are coalesced. Snapshots older than 15 minutes or retaining last-known values after a failed refresh are explicitly marked **Stale**; failed initial fetches show **Unavailable** or **Management authentication failed**.

### UI surfaces

- **Settings → Providers → CLIProxyAPI**: management key section, routing/pool accounts section, health check row, and full limits section (freshness banner, aggregated multi-account capacity summary card with all 7 health counts + waiting-for-reset + optional request/token totals, and expandable per-account rows).
- **Toolbar context ring & Usage popover**: compact `CLIProxyUsagePopoverSection` showing routing strategy, freshness, usable/total accounts, warning counts, model-filtered account rows, reset times, and refresh button. The context ring dot warns on auth errors, exhausted accounts, or pooled usage above 80%.

## Supported Models

Model discovery runs against `GET /v1/models` on the configured server. Any model returned by CLIProxyAPI is offered in CoCo's model picker without hardcoding a static model list.

## Security Notes

- TLS (`https://`) is required for all non-loopback hosts; plain `http://` is allowed only for loopback addresses (`127.0.0.1`, `localhost`, `::1`).
- Certificate verification is never disabled.
- Embedded URL credentials, query strings, and fragments are rejected.
- HTTP redirects are refused on authenticated API, health, and management requests.
- API keys and management keys are isolated in separate origin-bound Keychain scopes and never written to JSON config files, diagnostics, error messages, or logs.

## Troubleshooting

- **`Management authentication failed`**: verify the management key matches the configured CLIProxyAPI server and re-save it under **Settings → Providers → CLIProxyAPI → Management key**.
- **Stranded key warning after changing Base URL**: CoCo intentionally refuses to send an API or management key saved for an old origin to a new origin. Use the move action or remove and re-enter the key.
- **Account shows `Unavailable` limits**: the account is still tracked with its health and request counts, either because no built-in probe exists for that provider or its upstream quota call failed.
- **No accounts reported**: confirm the server responds to `/v8/management/credentials` or `/v0/management/auth-files` with a `files` array.

## Local Testing

Default tests never require a live CLIProxyAPI instance and use in-process `StubServer` and `FakeKeychain` doubles:

```sh
TEST_RUNNER_CFFIXED_USER_HOME="$PWD/.build/home" \
  xcodebuild test -project CoCo.xcodeproj -scheme CoCo -destination 'platform=macOS' -only-testing:CoCoTests
```

If you run a local CLIProxyAPI instance at `http://127.0.0.1:8317`, verify liveness manually with:

```sh
curl -fsS http://127.0.0.1:8317/healthz
```
