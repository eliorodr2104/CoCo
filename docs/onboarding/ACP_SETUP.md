# ACP & CLI Bridge Setup (Onboarding Blueprint)

This document captures the exact setup, bridge selection, authentication flow, MCP injection format, and verification steps for connecting CoCo to local coding agents. It serves as the direct blueprint for CoCo's upcoming **Settings** and **Onboarding** flows.

## 1. Bridge Matrix

CoCo routes every provider through a single `ProviderClientProtocol` interface (`CoCo/Core/ACP/ProviderClientProtocol.swift`). Depending on what each CLI natively supports, `ProviderRegistry` selects one of three concrete bridges:

| Provider | Bridge | Default Command | Auth / Login Command | MCP Injection |
|---|---|---|---|---|
| Antigravity (`antigravity`) | `.acp` (`ACPClient` + `StdioACPTransport`) | `agy acp` | `agy acp --login` | `session/new` → `mcpServers` (`env` as `{name, value}[]`) |
| Claude Code (`claudeCode`) | `.claudeCLI` (`ClaudeSessionClient`) | `claude --print --verbose --input-format=stream-json --output-format=stream-json` | `claude` | `mcp_set_servers` over standard input |
| Codex (`codex`) | `.codexCLI` (`CodexAppServerClient` + `StdioACPTransport`) | `codex app-server` | `codex login` | `thread/start` → `config.mcp_servers`, beside those of Codex's own `config.toml` |
| Gemini (`gemini`) | `.acp` (`ACPClient` + `StdioACPTransport`) | `gemini --acp` | Provider CLI login | `session/new` → `mcpServers` |
| CLIProxyAPI / API profiles | `.openAICompatible` (`CLIProxyDirectClient`), `.claudeCLI`, or `.codexCLI` | Direct HTTP/SSE or selected CLI | Optional origin-bound Keychain API & management keys | CLI runners keep bridge MCP; see [CLIPROXYAPI.md](../providers/CLIPROXYAPI.md) |

`ACPClient`, `CodexAppServerClient` and the plan-limits probe (`CodexLimitsReader`) share one JSON-RPC layer, `JSONRPCPeer`: requests with their limits, answers, notifications and refusals.

## 2. Binary Discovery (for Onboarding Step 1)

GUI macOS apps do not always inherit a user's interactive shell `PATH`. `StdioACPTransport.resolveExecutable(_:)` checks:

1. Explicit absolute or `~`-expanded paths.
2. Inherited `PATH`.
3. Common macOS install locations:
   - `/opt/homebrew/bin`
   - `/opt/homebrew/sbin`
   - `/usr/local/bin`
   - `~/.local/bin`
   - `~/.npm-global/bin`
   - `~/.nvm/current/bin`
   - `/usr/bin`, `/bin`

Onboarding should mark each provider as one of:
- **Ready**: executable found, handshake/probe passed, authenticated.
- **Needs Login**: executable found, handshake passed, `session/new` returned `-32000 Authentication required` (show the provider's `loginHint`).
- **Missing Binary**: executable not found (offer install docs or custom binary path override).
- **Error**: spawn or protocol error (surface `stderr` diagnostics).

## 3. Authentication Flows (for Onboarding Step 2)

- **Antigravity (`agy acp`):** Run `agy acp --login` interactively in Terminal. Its `initialize` response advertises three `authMethods`:
  - `oauth-personal`: Continue with Google
  - `gemini-api-key`: Gemini Developer API key
  - `agent-platform`: Gemini Enterprise Agent Platform (ADC)
- **Claude Code (`claude`):** Run `claude` once in Terminal to sign in via subscription or API key.
- **Codex (`codex`):** Run `codex login` in Terminal to sign in.

## 4. Permission Handling

- Native ACP agents (`.acp`) send bidirectional `session/request_permission` requests.
- `ProviderPermissionBridge` suspends the JSON-RPC call and shows the request as a card in the transcript (`AgentInteractionBubbleView`).
- Questions take the same way: `elicitation/create` forms of ACP agents (`ACPElicitationForm`) and Claude's `AskUserQuestion` become question cards, in the chat whose turn asks. A card goes when its turn ends, the agent disconnects or it withdraws the question (`$/cancel_request`, `control_cancel_request`). Without a permission handler neither is offered to the agent.
- The sidebar thread status automatically switches to `.waiting` while awaiting an approval or an answer and back to `.working` once given.

## 5. MCP Server Configuration

- Shared configs live in `MCPServerConfig` (`CoCo/Models/ACP/MCPServerConfig.swift`), supporting `stdio`, `http`, and `sse` transports.
- Disabled servers (`isEnabled == false`) are filtered out before session creation.
- **ACP format (`session/new`):** `env` and `headers` are encoded as arrays of `{"name": "...", "value": "..."}`.
- **Claude CLI format (`mcp_set_servers`):** `env` and `headers` are encoded as JSON objects and sent on standard input when the process of a chat starts, with nothing written to disk.
- **Prompts** reach both CLI bridges on standard input, never as an argument other processes could list.

## 6. Observed Machine Verification (2026-12-21)

Verified live through CoCo's `ProviderRegistry`. The `claudeCode` and `codex` rows are of the one-shot clients CoCo had then, which `ClaudeSessionClient` and `CodexAppServerClient` have replaced:

| Provider | Binary & Version | Bridge State & Capabilities | Live Turn / Session Result |
|---|---|---|---|
| `claudeCode` | `~/.local/bin/claude` (`2.1.353`) | `ready("Claude Code CLI", loadSession: true, imageInput: true, supportsMCPHTTP: true, supportsMCPSSE: true)` | **PASS**: `stopReason: end_turn`, response `["OK"]` (`LIVE_CLAUDE_PASS`) |
| `codex` | `/opt/homebrew/bin/codex` (`0.179.0`) | `ready("Codex CLI", loadSession: true, imageInput: true, supportsMCPHTTP: false, supportsMCPSSE: false)` | **PASS**: `stopReason: end_turn`, response `["OK"]` (`LIVE_CODEX_PASS`) |
| `antigravity` | `/opt/homebrew/bin/agy` (`1.5.30`) | `ready("Antigravity ACP Server", loadSession: true, imageInput: true, supportsMCPHTTP: true, supportsMCPSSE: false)` | **HANDSHAKE PASS / AUTH REQUIRED**: `session/new` returned `rpcError(code: -32000, message: "Authentication required")` until `agy acp --login` is completed (`LIVE_AGY_HANDSHAKE_PASS`) |
| `gemini` | Not installed | - | Skipped (executable not found) |

Earlier isolated verification also passed:
- Mock stdio NDJSON loopback (`StdioACPTransport` + `ACPClient`).
- Multi-turn `ACPClient` + `ProviderPermissionBridge` + `ProviderTurnAdapter` + `InMemoryConversationSource`.
