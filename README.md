<h1 align="center">CoCo</h1>

<p align="center"><strong>Stop running a browser just to talk to your coding agents.</strong></p>

<p align="center">A lightweight, native macOS workspace built with Swift, SwiftUI, AppKit, and Metal. One fast interface for Claude Code, Codex, Antigravity, Gemini, or any ACP-compatible agent, with live code context, explicit approvals, and zero lock-in.</p>

<p align="center">
  <a href="https://github.com/eliorodr2104/CoCo/releases/tag/v0.0.2"><img src="https://img.shields.io/badge/Release-v0.0.2-7C3AED?style=flat-square" alt="Download CoCo v0.0.2" /></a>
  <a href="docs/roadmap/ARCHITECTURE_AUDIT.md"><img src="https://img.shields.io/badge/Docs-Roadmap-0A84FF?style=flat-square" alt="Roadmap and architecture docs" /></a>
  <a href="docs/onboarding/ACP_SETUP.md"><img src="https://img.shields.io/badge/Protocol-ACP%20%7C%20CLI-30D158?style=flat-square" alt="ACP and CLI bridges" /></a>
  <a href="#license"><img src="https://img.shields.io/badge/License-AGPL--3.0-E5484D?style=flat-square" alt="License: AGPL-3.0" /></a>
  <img src="https://img.shields.io/badge/Platform-macOS%2026.6%2B-1D1D1F?style=flat-square&logo=apple&logoColor=white" alt="Platform: macOS 26.6+" />
</p>

## Download

Download the latest Apple Silicon build directly from the **[v0.0.2 Release](https://github.com/eliorodr2104/CoCo/releases/tag/v0.0.2)**:

- **[`CoCo-0.0.2-arm64.dmg`](https://github.com/eliorodr2104/CoCo/releases/download/v0.0.2/CoCo-0.0.2-arm64.dmg)** · [SHA-256 checksum](https://github.com/eliorodr2104/CoCo/releases/download/v0.0.2/CoCo-0.0.2-arm64.dmg.sha256)

Requires **macOS 26.6 or later** on Apple Silicon. CoCo builds are currently **ad-hoc signed (not notarized)** — drag `CoCo.app` to `Applications`, then run:

```sh
xattr -dr com.apple.quarantine /Applications/CoCo.app
```

Verify your download with:

```sh
shasum -a 256 -c CoCo-0.0.2-arm64.dmg.sha256
```

## Preview & Video

<p align="center">
  <a href="https://github.com/eliorodr2104/CoCo/releases/download/v0.0.1/coco-showcase-4k120.mp4">
    <img src="docs/assets/coco-showcase-preview.jpg" width="900" alt="CoCo macOS app walkthrough (4K 120 fps)" />
  </a>
</p>

<p align="center">
  <sub><a href="https://github.com/eliorodr2104/CoCo/releases/download/v0.0.1/coco-showcase-4k120.mp4"><strong>Watch the full walkthrough (4K · 120 fps · HEVC, 95 s)</strong></a> — Onboarding, New Chat, Transcript &amp; Tools, Git &amp; Ask to Fix, Quote &amp; Composer, Context &amp; Usage, Diff &amp; Details, Living Glass Sidebar, Settings &amp; CLIProxyAPI, Dark &amp; Light themes.</sub>
</p>

## Benchmarks

Measured locally on a **Release** build (`CoCo.app`) with an isolated temporary `HOME` directory (no live provider calls), on **Apple M4 (16 GB RAM)**, **macOS 27.3 (26C62)**, **Xcode 27.3 (27C47)** using `du`, `ps`, `footprint`, `sample` (5 s), `xctrace` (`Time Profiler`, 250 ms microhang threshold), and a CoreGraphics `CGWindowListCopyWindowInfo` launch probe:

| Scenario | Launch to window | Memory (`phys_footprint`) | RSS | Idle CPU (10 s delta) | Main-thread hangs (`>250 ms`) |
| --- | --- | --- | --- | --- | --- |
| App bundle size | n/a | 15 MB (`15,824 KB`) on disk | n/a | n/a | n/a |
| Fresh launch (onboarding) | n/a | 55 MB | 95–100 MB | 0.1% (`0.01 s`) | n/a |
| Empty workspace | 0.88–1.13 s (median 1.09 s) | 58–95 MB (154 MB launch spike) | 121–149 MB | 1.9% during settle, 0.0% after | n/a |
| Loaded (12 projects, 60 threads, 1,240 msgs, 1.04 MB JSON) | 0.90–1.00 s (median 0.96 s) | 90–97 MB | 147–149 MB | 0.00% (`0.00 s`) | n/a |
| Stress (20 projects, 200 threads, 5,275 msgs, 5.25 MB JSON) | n/a | 70–90 MB settled (169 MB launch spike) | 129–148 MB | 0.1–0.6% (`0.01–0.06 s`) | 0 (`potential-hangs`: 0, `hang-risks`: 0) |

Idle main-thread sampling (5 s) showed **4,314 / 4,314** samples (empty) and **4,121 / 4,145** samples (loaded) sleeping in `mach_msg2_trap`, confirming zero idle polling loops or stray timers. `leaks` reported **0 leaks for 0 bytes** across 219,132 malloced nodes on a settled Release launch.

### Measured ProMotion frame rates (`120 Hz` capture)

Captured directly from CoCo on an M4 MacBook Pro built-in **120 Hz** display via `ScreenCaptureKit` (no frame interpolation):

| Active area | Measured unique frames / s |
| --- | --- |
| Onboarding | ~100–110 fps |
| Chat transcript | 88–99 fps |
| Living Glass Sidebar & filters | ~75–100 fps |
| Glass droplet morph | ~76 fps |
| Diff & Details *(active optimization target)* | ~28–47 fps |

## Key Features

- **Unified ACP & CLI registry** — stdio JSON-RPC (`ACPClient`), Claude Code two-way stream-JSON client (`ClaudeSessionClient`), `codex app-server` client (`CodexAppServerClient`), and bidirectional permission bridging (`ACPPermissionBridge`), plus **API profiles** (`CLIProxyAPI`, Ollama, OpenRouter, custom) that run chats through Claude Code or Codex against your own server, with Keychain-bound secrets and `/v1/models` discovery.
- **Native AppKit transcript** (`TranscriptHost`) — bounded timeline projection, prepared text layout, hit-tested file links and actions, syntax-highlighted code blocks, inline Git commit graphs with blended branch lanes, failure rows with `Ask to fix` proposals, and Metal/Core Animation progress cues honoring Reduce Motion.
- **Composer, multi-quote & attachments** — keyboard navigation, model/effort picker, pasteboard and full-composer drag-and-drop image/file attachments with persistent draft thumbnails and failure retention, multi-quote extraction in Metal with note editing and composer absorption, queue/steer shoulder, and inline approval banners.
- **Chat toolbar, usage popover & handoff** — clean thread title with rename, scroll-under blur fade, live context ring opening a charts-driven `Context & Usage` popover, empty-chat usage dashboard, and inline provider-handoff dividers when switching agents with preserved history.
- **Diff morph card & `Details` inspector** — uncommitted/staged/against-main diff card opening smoothly over the composer with hunk review and code-piece extraction, plus trailing `Details` tree (`Changes`, `Commits`, `Worktrees`) with concentric rails and status marks.
- **Living Glass Sidebar** — project-grouped continuous tree with traveling light (active window only, budgeted), hover branch highlight, node-aligned selection capsule, pill search bar with compact morphing filter boxes (`Status`, `Provider`, `Last active`), waiting-chat alerts, and `Pinned` / `Archived` sections.
- **Native macOS Settings (`COCO-008`)** — `NavigationSplitView` sidebar with live search (`⌘F`), compact sliding segmented pickers, scope selector (`This Mac` vs. project overrides with one-click `Reset`), guided provider setup with collapsed `Advanced` details, clean MCP rows and secret destination-binding warnings, plain-language permissions & redacted diagnostics, and 6 adaptive Light/Dark themes (`Graphite`, `Tokyo Night`, `Nord`, `Monokai`, `Gruvbox`, `Solarized`).
- **Guided onboarding** — discovers local CLIs, walks through authentication and workspace/MCP setup, offers theme selection with live preview, and transitions directly into chat with the glass-droplet morph.
- **Durable local-first storage & background turns** — atomic `0600` JSON persistence for projects, threads, messages, drafts, and usage ledger; secrets stay strictly in the macOS Keychain; switching chats keeps active turns running in the background; installer DMG offers eject & Trash on launch from `Applications`.
- **Automated test suite** — **733 passing tests** in `CoCoTests` mirroring the source tree.

## Why CoCo

Most developer tools today have stopped respecting the person sitting at the keyboard.

Shipping a bundled Chromium instance to render Markdown and a diff is not a shortcut, it is giving up. Even official desktop apps from major providers eat gigabytes of RAM, drop frames while scrolling, and feel sluggish for work that should be instantaneous. Meanwhile, most third-party multi-agent apps mistake changelog length for taste: they pile on uncurated features, bury simple actions behind cluttered chrome, and never stop to ask what an experienced engineer actually needs to read, verify, and ship.

And almost none of them bridge agent work with how real engineers actually inspect code. A scrolling chat log is not an IDE. When agents are editing a codebase, you want to see the changes live, highlight the folders and files that matter, inspect diffs directly beside the conversation, and approve actions with exact scope.

That is why CoCo exists.

- **Native speed, not web bloat.** Written in Swift, AppKit, SwiftUI, and Metal. Fast startup, crisp typography, smooth scrolling, and a real transcript engine instead of a DOM glued together with hope.
- **Built for experienced engineers, not feature checklists.** Every control earns its place. If a workflow cannot be made clear, fast, and predictable, it stays out until it can.
- **IDE-grade visibility around every agent.** Inspect workspace changes, highlight affected folders, follow diffs live, and keep approvals tied to the exact project and turn. *(The trailing Git changes inspector, commit graph, and worktree views ship today; the full file drawer and in-app PTY terminal are tracked in M3.)*
- **One clean home for multiple providers.** No lock-in, no forced accounts, no token markup. Talk directly to the CLIs you already authenticate locally and switch providers without throwing away your workflow.

## Philosophy

Agents should not turn good engineers into prompt operators churning out more slop faster. If you already knew how to build software well, modern agents should make you **10x sharper**: turning clear ideas into tighter, faster, more thoughtful products with fewer human mistakes and less noise.

CoCo is built to amplify judgment, not replace it.

## Technical Details

<details>
<summary><strong>Supported agent bridges (ACP, CLI &amp; CLIProxyAPI)</strong></summary>

<br>

Every provider implements `ACPClientProtocol` (`CoCo/Core/ACP/ACPClientProtocol.swift`). `ACPProviderRegistry` selects the right bridge per profile:

| Provider | Bridge | Default Command | Auth / Login | MCP Injection |
| --- | --- | --- | --- | --- |
| Antigravity (`antigravity`) | `.acp` (`ACPClient`) | `agy acp` | `agy acp --login` | `session/new` (`mcpServers`) |
| Claude Code (`claudeCode`) | `.claudeCLI` (`ClaudeSessionClient`) | `claude --print --verbose --input-format=stream-json --output-format=stream-json` | `claude` | `mcp_set_servers` over standard input |
| Codex (`codex`) | `.codexCLI` (`CodexAppServerClient`) | `codex app-server` | `codex login` | `thread/start` (`config.mcp_servers`), beside those of Codex's own config |
| Gemini (`gemini`) | `.acp` (`ACPClient`) | `gemini --acp` | Provider CLI login | `session/new` (`mcpServers`) |
| OpenCode / Mistral / Kimi | `.acp` (`ACPClient`) | Profile-configured | Provider CLI login | `session/new` (`mcpServers`) |
| API profiles: `CLIProxyAPI`, Ollama, OpenRouter, custom | `.claudeCLI` or `.codexCLI`, as chosen; `CLIProxyClient` lists `/v1/models` | `claude` or `codex app-server`, against a loopback `http://` or remote `https://` server | Optional API key in Keychain (bound to `scheme://host:port`), passed only in the child environment | As the chosen bridge |

OpenAI API and Anthropic API are listed in Settings as direct-API slots for M5. See [docs/onboarding/ACP_SETUP.md](docs/onboarding/ACP_SETUP.md) for binary discovery locations, capability flags, permission flow, and verification notes.

</details>

<details>
<summary><strong>Architecture &amp; engineering constraints</strong></summary>

<br>

Source roots stay fixed under `CoCo/`:

```text
CoCo/
  Core/            Protocols, transport contracts, layout & motion utilities
  Engine/          ACP/CLI clients, CLIProxyAPI, Git, persistence, onboarding & settings services
  Models/          Sendable value types and domain models
  Views/           SwiftUI shells, AppKit transcript, composer, inspector, sidebar, onboarding, settings
  Components/      Reusable native surfaces, Metal shaders, icons, motion views
  Assets.xcassets/ Themes, syntax palettes, provider marks
  AppIcon.icon/    Native Icon Composer bundle (frameless editor, concentric continuous curves)
CoCoTests/         Unit tests mirroring CoCo/ (733 tests)
CoCoUITests/       UI tests mirroring CoCo/
packaging/
  dmg/             Graphite horizon installer background & layout scripts
  icon/            Deterministic icon generator & SVG layers
docs/
  onboarding/      Bridge matrix, discovery, auth & verification guide
  roadmap/         Architecture roadmap & launch playbook
  issues/          Milestone backlog (COCO-001 … COCO-022)
```

Key engineering constraints (see [AGENTS.md](AGENTS.md)):

- Default `MainActor` isolation with `SWIFT_APPROACHABLE_CONCURRENCY = YES` and `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`; pure models and off-main helpers are explicitly `nonisolated` and `Sendable`.
- One type per file; large types split into `Type+Part.swift` extensions.
- Concrete services constructed only in the composition root (`MyApp` / `ShellModel` / `AppServices`).
- AppKit code guarded with `#if os(macOS)`.
- Release packaging uses `.github/workflows/release-dmg.yml` on `xcode-27` arm64 runners with automatic `MetalToolchain` setup.

</details>

<details>
<summary><strong>Memory profiling findings</strong></summary>

<br>

- **Zero leaks:** `leaks` reported **0 leaks for 0 bytes** across 219,132 malloced nodes on a settled Release launch.
- **Transient graphics spike at launch (`54 MB` unmapped graphics + `28 MB` `IOSurface`):** system Metal / `CoreAnimation` / Liquid Glass initial window backing surfaces (`CA::OGL::new_metal_context`), reclaimed automatically to `2.6 MB` graphics / `13 MB` `IOSurface` within ~10 s.
- **Single `19 MB` `Malloc Large` region:** traced with `MallocStackLogging` + `malloc_history` entirely to Apple's system Metal binary archive loader (`-[_MTLBinaryArchive loadFromURL:error:]`), not CoCo code.
- **Current interactive profiling focus:** sustained 120 Hz ProMotion smoothness in `Diff & Details` (~28–47 fps measured) and glass morphing (~76 fps measured).

</details>

<details>
<summary><strong>Roadmap (M1–M7)</strong></summary>

<br>

Work is tracked locally in [docs/issues/INDEX.md](docs/issues/INDEX.md) across seven milestones:

1. **M1 · Foundations, Toolbar & Provider Hub** *(in progress)* — test targets, MCP manager, onboarding, durable persistence, workspace identity, attachments, toolbar/usage popover, `CLIProxyAPI` discovery, `v0.0.1` packaging & app icon. Live E2E verification across real agents remains in progress.
2. **M2 · Sidebar UI/UX Rework** *(done)* — Living Glass Tree, node-aligned selection capsule, pill search, compact filter boxes, waiting-chat alerts, `Pinned` / `Archived`.
3. **M3 · File Inspector & In-App Terminal** *(backlog)* — native file reader/editor drawer (`COCO-016`) and in-app PTY terminal.
4. **M4 · Settings UI/UX Rework** *(done)* — native macOS shell with CoCo polish, sliding segmented picker, scope/override badges, guided provider & MCP setup, readable permissions & diagnostics (`COCO-008`).
5. **M5 · Real Provider Chat, Direct APIs & Proxy** *(backlog)* — API profiles through Claude Code and Codex (done), `OpenAI API` and `Anthropic API` slots, and full E2E verification.
6. **M6 · Multi-Agent UI/UX & Orchestration** *(backlog)* — live parallel agent overview, delegated tasks, permission routing, comparison & handoff (`COCO-021`).
7. **M7 · Power Features & Productivity** *(backlog)* — transcript find (`⌘F`), advanced worktrees/PR views, reusable prompts & skills, command palette (`⌘K`), context compaction, opt-in preview.

For the full technical rationale and distribution plan, see [docs/roadmap/ARCHITECTURE_AUDIT.md](docs/roadmap/ARCHITECTURE_AUDIT.md) and [docs/roadmap/LAUNCH_PLAYBOOK.md](docs/roadmap/LAUNCH_PLAYBOOK.md).

</details>

## Building, Testing & Contributing

### Build from source

CoCo targets **macOS 26.6+** and uses Xcode 27's `project.xcproj` format:

1. Clone the repository and open `CoCo.xcodeproj` in **Xcode 27+**.
2. Ensure the Metal Toolchain component is installed (`xcodebuild -downloadComponent MetalToolchain`).
3. Select the `CoCo` scheme and build/run (Automatic signing is enabled; adjust `DEVELOPMENT_TEAM` in Xcode for your local account).
4. On first launch, CoCo discovers installed CLIs (`claude`, `codex`, `agy`, `gemini`), verifies readiness, and guides you through workspace folders, permissions, MCP servers, and theme selection.

### Running tests

Always isolate test storage so local app data in `~/Library/Application Support/CoCo/` is untouched:

```sh
TEST_RUNNER_CFFIXED_USER_HOME="$PWD/.build/home" \
  xcodebuild test -project CoCo.xcodeproj -scheme CoCo -destination 'platform=macOS' -only-testing:CoCoTests
```

### Contributing

Read [AGENTS.md](AGENTS.md) and [docs/issues/README.md](docs/issues/README.md) for layout, concurrency, and verification conventions. Keep PRs focused, avoid adding compiler warnings, and never commit local paths, credentials, or `xcuserdata/`.

## License

[GNU Affero General Public License v3.0 (AGPL-3.0)](LICENSE), Copyright © 2026 Eliomar Rodriguez.
