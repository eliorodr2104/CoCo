<h1 align="center">CoCo</h1>

<p align="center"><strong>A native macOS workspace for running local coding agents without losing context.</strong></p>

<p align="center">Built with Swift, SwiftUI, AppKit, and Metal. Connect your existing CLIs—Claude Code, Codex, Antigravity, or any ACP-compatible agent—with a calm reading surface, explicit approvals, and zero lock-in.</p>

<p align="center">
  <a href="docs/roadmap/ARCHITECTURE_AUDIT.md"><img src="https://img.shields.io/badge/Docs-Roadmap-0A84FF?style=flat-square" alt="Roadmap and architecture docs" /></a>
  <a href="docs/onboarding/ACP_SETUP.md"><img src="https://img.shields.io/badge/Protocol-ACP%20%7C%20CLI-30D158?style=flat-square" alt="ACP and CLI bridges" /></a>
  <a href="#license"><img src="https://img.shields.io/badge/License-AGPL--3.0-E5484D?style=flat-square" alt="License: AGPL-3.0" /></a>
  <img src="https://img.shields.io/badge/Platform-macOS-1D1D1F?style=flat-square&logo=apple&logoColor=white" alt="Platform: macOS" />
</p>

## Why CoCo

When multiple coding agents run in parallel, terminal tabs and heavy web wrappers make it hard to read history carefully, track which project owns a diff, or verify what an approval actually allows.

I built CoCo to get a fast, native Mac interface that stays out of the way:

- **Native reading first.** High-contrast Markdown, syntax-highlighted code blocks, collapsible tool steps, and smooth scrolling powered by an AppKit transcript engine rather than a web view.
- **Explicit boundaries.** Approvals, workspace folders, and MCP servers belong to a specific project and turn—never buried inside a streaming log.
- **Keep your existing tools.** No proxy, no token markup, no forced accounts. CoCo talks directly to the agent CLIs you already authenticate locally.

## Get started

CoCo targets **macOS** and opens directly in Xcode.

1. Clone the repository and open `CoCo.xcodeproj`.
2. Select the `CoCo` scheme and build/run (signing uses Automatic signing—adjust `DEVELOPMENT_TEAM` in Xcode for your local account).
3. On first launch, CoCo discovers installed CLIs (`claude`, `codex`, `agy`, `gemini`), verifies readiness, and lets you pick a project folder and optional MCP servers.
4. Start a conversation, review streamed output and tool steps, and approve or reject permission requests from the banner above the composer.

<details>
<summary>Supported agent bridges (ACP & CLI)</summary>

<br>

Every provider implements `ACPClientProtocol` (`CoCo/Core/ACP/ACPClientProtocol.swift`). `ACPProviderRegistry` selects the right bridge per profile:

| Provider | Bridge | Default Command | Auth / Login | MCP Injection |
| --- | --- | --- | --- | --- |
| Antigravity (`antigravity`) | `.acp` (`ACPClient`) | `agy acp` | `agy acp --login` | `session/new` (`mcpServers`) |
| Claude Code (`claudeCode`) | `.claudeCLI` (`ClaudeCLIClient`) | `claude --print --output-format=stream-json --verbose` | `claude` | Temporary `--mcp-config <file>` |
| Codex (`codex`) | `.codexCLI` (`CodexCLIClient`) | `codex exec --json --skip-git-repo-check` | `codex login` | Managed by Codex config |
| Gemini (`gemini`) | `.acp` (`ACPClient`) | `gemini --experimental-acp` | Provider CLI login | `session/new` (`mcpServers`) |

See [docs/onboarding/ACP_SETUP.md](docs/onboarding/ACP_SETUP.md) for binary discovery locations, capability flags, permission flow, and verification notes.

</details>

## What works today

- **Unified ACP & CLI registry** with stdio JSON-RPC (`ACPClient`), Claude Code stream-JSON adapter (`ClaudeCLIClient`), Codex exec adapter (`CodexCLIClient`), and bidirectional permission bridging (`ACPPermissionBridge`).
- **Native AppKit transcript** (`TranscriptHost`) with bounded timeline projection, prepared text layout, hit-tested links/actions, file extension icons, attachments shelf, and Metal/Core Animation progress cues honoring Reduce Motion.
- **Composer & controls** with keyboard navigation, model/effort picker, pasteboard attachment intake, queued follow-ups, floating droplet popups, and inline approval banner.
- **Sidebar & workspace navigation** with grouped projects, thread status marks (working, waiting, finished, error), search filtering, and trailing Git changes inspector.
- **Settings & themes** with global vs. per-project override foundations, MCP server configuration, permission policy, keyboard shortcuts, and multiple adaptive color themes (Graphite, Gruvbox, Monokai, Nord, Solarized, TokyoNight).
- **Onboarding flow** guiding CLI discovery, authentication hints, workspace selection, MCP setup, and theme choice.
- **Automated test suites** (`CoCoTests`, `CoCoUITests`) mirroring the source tree.

## Architecture

Source roots stay fixed under `CoCo/`:

```text
CoCo/
  Core/         Protocols, transport contracts, layout & motion utilities
  Engine/       ACP/CLI clients, Git, persistence, onboarding & settings services
  Models/       Sendable value types and domain models
  Views/        SwiftUI shells, AppKit transcript, composer, inspector, onboarding, settings
  Components/   Reusable native surfaces, Metal shaders, icons, motion views
  Assets.xcassets/
CoCoTests/      Unit tests mirroring CoCo/
CoCoUITests/    UI tests mirroring CoCo/
docs/
  onboarding/   Bridge matrix, discovery, auth & verification guide
  roadmap/      Architecture roadmap & launch playbook
  issues/       Milestone backlog (COCO-001 … COCO-022)
```

Key engineering constraints (see [AGENTS.md](AGENTS.md)):

- Default `MainActor` isolation with `SWIFT_APPROACHABLE_CONCURRENCY = YES` and member import visibility enabled; pure models and off-main helpers are explicitly `nonisolated` and `Sendable`.
- One type per file; large types split into `Type+Part.swift` extensions.
- Concrete services constructed only in the composition root (`MyApp` / `ShellView` / app model).
- AppKit code guarded with `#if os(macOS)`.

## Roadmap

Work is tracked locally in [docs/issues/INDEX.md](docs/issues/INDEX.md) across five milestones:

1. **M1 · Live ACP & MCP Setup** — deterministic fixtures, discovery, readiness, redacted diagnostics, project-scoped MCP, and approval policy.
2. **M2 · Onboarding & Settings** — shared probes, inheritance UI, live session options, Light Mode & accessibility pass.
3. **M3 · Persistence & Workspaces** — durable history, security-scoped workspace restoration, resume/fork/switch, worktrees & diffs.
4. **M4 · Transcript & Editor Polish** — attachment byte delivery, file reader/editor drawer, full-history search, reusable prompts.
5. **M5 · Orchestration & Power Features** — command palette, explicit compaction, delegated child tasks, opt-in preview.

For the full technical rationale and distribution plan, see [docs/roadmap/ARCHITECTURE_AUDIT.md](docs/roadmap/ARCHITECTURE_AUDIT.md) and [docs/roadmap/LAUNCH_PLAYBOOK.md](docs/roadmap/LAUNCH_PLAYBOOK.md).

## Running tests

```sh
xcodebuild test -project CoCo.xcodeproj -scheme CoCo -destination 'platform=macOS'
```

*(Note: verify signing and local toolchains before running UI or live-provider checks.)*

## Contribute

Read [AGENTS.md](AGENTS.md) and [docs/issues/README.md](docs/issues/README.md) for layout, concurrency, and verification conventions. Keep PRs focused, avoid adding compiler warnings, and never commit local paths, credentials, or `xcuserdata/`.

## License

[GNU Affero General Public License v3.0 (AGPL-3.0)](LICENSE), Copyright © 2026 Eliomar Rodriguez.
