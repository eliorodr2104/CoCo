# ACP & CLI Bridge Setup (Onboarding Blueprint)

This document captures the exact setup, bridge selection, authentication flow, MCP injection format, and verification steps for connecting CoCo to local coding agents. It serves as the direct blueprint for CoCo's upcoming **Settings** and **Onboarding** flows.

## 1. Bridge Matrix

CoCo routes every provider through a single `ACPClientProtocol` interface (`CoCo/Core/ACP/ACPClientProtocol.swift`). Depending on what each CLI natively supports, `ACPProviderRegistry` selects one of three concrete bridges:

| Provider | Bridge | Default Command | Auth / Login Command | MCP Injection |
|---|---|---|---|---|
| Antigravity (`antigravity`) | `.acp` (`ACPClient` + `StdioACPTransport`) | `agy acp` | `agy acp --login` | `session/new` → `mcpServers` (`env` as `{name, value}[]`) |
| Claude Code (`claudeCode`) | `.claudeCLI` (`ClaudeCLIClient`) | `claude --print --output-format=stream-json --verbose` | `claude` | Temporary `--mcp-config <file.json>` |
| Codex (`codex`) | `.codexCLI` (`CodexCLIClient`) | `codex exec --json --skip-git-repo-check` | `codex login` | Managed by Codex `config.toml` / future `app-server` bridge |
| Gemini (`gemini`) | `.acp` (`ACPClient` + `StdioACPTransport`) | `gemini --acp` | Provider CLI login | `session/new` → `mcpServers` |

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
- `ACPPermissionBridge` suspends the JSON-RPC call and shows the request as a card in the transcript (`AgentInteractionBubbleView`).
- The sidebar thread status automatically switches to `.waiting` while awaiting user approval and back to `.working` once answered.

## 5. MCP Server Configuration

- Shared configs live in `MCPServerConfig` (`CoCo/Models/ACP/MCPServerConfig.swift`), supporting `stdio`, `http`, and `sse` transports.
- Disabled servers (`isEnabled == false`) are filtered out before session creation.
- **ACP format (`session/new`):** `env` and `headers` are encoded as arrays of `{"name": "...", "value": "..."}`.
- **Claude CLI format (`--mcp-config`):** `env` and `headers` are encoded as JSON objects in a temporary file only this account can read (`0600`), deleted when the turn ends. What a crash leaves behind is removed at the next launch.
- **Prompts** reach both CLI bridges on standard input, never as an argument other processes could list.

## 6. Observed Machine Verification (2026-12-21)

Verified live through CoCo's `ACPProviderRegistry` (`ClaudeCLIClient`, `CodexCLIClient`, and `ACPClient` + `StdioACPTransport`):

| Provider | Binary & Version | Bridge State & Capabilities | Live Turn / Session Result |
|---|---|---|---|
| `claudeCode` | `~/.local/bin/claude` (`2.1.353`) | `ready("Claude Code CLI", loadSession: true, imageInput: true, supportsMCPHTTP: true, supportsMCPSSE: true)` | **PASS**: `stopReason: end_turn`, response `["OK"]` (`LIVE_CLAUDE_PASS`) |
| `codex` | `/opt/homebrew/bin/codex` (`0.179.0`) | `ready("Codex CLI", loadSession: true, imageInput: true, supportsMCPHTTP: false, supportsMCPSSE: false)` | **PASS**: `stopReason: end_turn`, response `["OK"]` (`LIVE_CODEX_PASS`) |
| `antigravity` | `/opt/homebrew/bin/agy` (`1.5.30`) | `ready("Antigravity ACP Server", loadSession: true, imageInput: true, supportsMCPHTTP: true, supportsMCPSSE: false)` | **HANDSHAKE PASS / AUTH REQUIRED**: `session/new` returned `rpcError(code: -32000, message: "Authentication required")` until `agy acp --login` is completed (`LIVE_AGY_HANDSHAKE_PASS`) |
| `gemini` | Not installed | - | Skipped (executable not found) |

Earlier isolated verification also passed:
- Mock stdio NDJSON loopback (`StdioACPTransport` + `ACPClient`).
- Multi-turn `ACPClient` + `ACPPermissionBridge` + `ACPTurnAdapter` + `InMemoryConversationSource`.
