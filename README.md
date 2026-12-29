<h1 align="center">CoCo</h1>

<p align="center"><strong>Work with coding agents and review their diffs in one native macOS app.</strong></p>

<p align="center">CoCo connects to Claude Code, Codex, Antigravity, Gemini, and other ACP-compatible agents. Follow edits as they happen, approve actions in the chat, and switch agents without losing the conversation.</p>

<p align="center">
  <a href="https://github.com/eliorodr2104/CoCo/releases/tag/v0.1.2"><img src="https://img.shields.io/badge/Release-v0.1.2-7C3AED?style=flat-square" alt="Download CoCo v0.1.2" /></a>
  <a href="docs/roadmap/ARCHITECTURE_AUDIT.md"><img src="https://img.shields.io/badge/Docs-Roadmap-0A84FF?style=flat-square" alt="Roadmap and architecture docs" /></a>
  <a href="docs/onboarding/ACP_SETUP.md"><img src="https://img.shields.io/badge/Protocol-ACP%20%7C%20CLI-30D158?style=flat-square" alt="ACP and CLI bridges" /></a>
  <a href="#license"><img src="https://img.shields.io/badge/License-AGPL--3.0-E5484D?style=flat-square" alt="License: AGPL-3.0" /></a>
  <img src="https://img.shields.io/badge/Platform-macOS%2026.0%2B-1D1D1F?style=flat-square&logo=apple&logoColor=white" alt="Platform: macOS 26.0+" />
</p>

## Download

**[CoCo v0.1.2](https://github.com/eliorodr2104/CoCo/releases/tag/v0.1.2)** requires **macOS 26.0 or later** on Apple Silicon.

**Already on v0.0.3–v0.1.1? Update directly from the toolbar** with signed binary `.delta` updates.

- **[`CoCo-0.1.2-arm64.dmg`](https://github.com/eliorodr2104/CoCo/releases/download/v0.1.2/CoCo-0.1.2-arm64.dmg)** · [SHA-256 checksum](https://github.com/eliorodr2104/CoCo/releases/download/v0.1.2/CoCo-0.1.2-arm64.dmg.sha256)

Save both files in the same folder. From there, verify the disk image.

```sh
shasum -a 256 -c CoCo-0.1.2-arm64.dmg.sha256
```

CoCo is **signed ad hoc and has not been notarized**. If the checksum matches and you trust the download, open the disk image and drag `CoCo.app` to `Applications`. Then remove the quarantine attribute.

```sh
xattr -dr com.apple.quarantine /Applications/CoCo.app
```

## Preview & Video

<p align="center">
  <a href="https://github.com/eliorodr2104/CoCo/releases/download/v0.0.1/coco-showcase-4k120.mp4">
    <img src="docs/assets/coco-showcase-preview.jpg" width="900" alt="CoCo macOS app walkthrough (4K 120 fps)" />
  </a>
</p>

<p align="center">
  <sub><a href="https://github.com/eliorodr2104/CoCo/releases/download/v0.0.1/coco-showcase-4k120.mp4"><strong>Watch the walkthrough (4K · 120 fps · HEVC, 95 s)</strong></a><br>
  Follow a chat from onboarding through tool calls, Git diffs, and Ask to fix. See how to quote text in the composer, check Context &amp; Usage, review Diff &amp; Details, filter the Living Glass Sidebar, configure CLIProxyAPI in Settings, and switch between light and dark themes.</sub>
</p>

## Benchmarks

These measurements come from a **Release** build of `CoCo.app` on an **Apple M4 with 16 GB of RAM**, running **macOS 27.3 (26C62)** with **Xcode 27.3 (27C47)**. The app ran with an isolated temporary `HOME` and made no live provider calls.

A CoreGraphics probe used `CGWindowListCopyWindowInfo` to time the first window. The other measurements used `du`, `ps`, `footprint`, `sample` (5 s), and `xctrace` (Time Profiler, 250 ms microhang threshold).

| Scenario | Launch to window | Memory (`phys_footprint`) | RSS | Idle CPU (10 s delta) | Main-thread hangs (`>250 ms`) |
| --- | --- | --- | --- | --- | --- |
| App bundle size | n/a | 15 MB (`15,824 KB`) on disk | n/a | n/a | n/a |
| Fresh launch (onboarding) | n/a | 55 MB | 95–100 MB | 0.1% (`0.01 s`) | n/a |
| Empty workspace | 0.88–1.13 s (median 1.09 s) | 58–95 MB (154 MB launch spike) | 121–149 MB | 1.9% during settle, 0.0% after | n/a |
| Loaded (12 projects, 60 threads, 1,240 msgs, 1.04 MB JSON) | 0.90–1.00 s (median 0.96 s) | 90–97 MB | 147–149 MB | 0.00% (`0.00 s`) | n/a |
| Stress (20 projects, 200 threads, 5,275 msgs, 5.25 MB JSON) | n/a | 70–90 MB settled (169 MB launch spike) | 129–148 MB | 0.1–0.6% (`0.01–0.06 s`) | 0 (`potential-hangs`: 0, `hang-risks`: 0) |

Over 5 seconds at idle, the main thread was asleep in `mach_msg2_trap` in **4,314 of 4,314** samples with an empty workspace and **4,121 of 4,145** with the loaded workspace. After startup, `leaks` reported **0 leaks for 0 bytes** across 219,132 malloced nodes.

### Measured ProMotion frame rates (`120 Hz` capture)

Without a recorder, the Release build ran at **110–119 fps** across the scenes tested on an M4 MacBook Pro with a **120 Hz** display. Typing in `New chat` stalled for 10–11 ms.

The table shows unique frames per second **while recording** the built-in display with `ScreenCaptureKit`. There’s no frame interpolation. In these runs, typing stalls fell from 54 to 12 ms and the pause at the end of onboarding fell from 325 to 130 ms.

| Active area | Measured unique frames / s | Hitch rate (`xctrace`) |
| --- | --- | --- |
| Onboarding glass droplet | 106 fps *(was 75)* | 13 ms/s |
| Chat transcript scroll | 89 fps | 15–35 ms/s |
| Living Glass Sidebar & filters | 96–97 fps | 8–16 ms/s |
| Theme switch (Dark to Light) | 106 fps *(was 100)* | 0 ms/s |
| Diff card open (1,500 lines) | 99 fps *(was 76)* | 18 ms/s *(was 110)* |
| Diff card scroll (1,500 lines) | 102 fps *(was 50)* | 8 ms/s *(was 505)* |
| `Details` open / close (card open) | 73–74 fps *(was 41–43)* | 8–20 ms/s *(was 67–103)* |
| `Details` open (no card) | 97 fps *(was 54)* | 48 ms/s *(was 94)* |
| `QuoteCard` + `Details` resize | 83–91 fps *(was 42–45)* | 40–73 ms/s *(was 94–108)* |
| `/` command popup (260 commands) | 83–96 fps | n/a |

## Key Features

- **Agent connections.** `ACPClient` uses JSON-RPC over stdio. `ClaudeSessionClient` exchanges stream-JSON with Claude Code, and `CodexAppServerClient` talks to `codex app-server`. `ProviderPermissionBridge` routes requests to the chat and sends your decisions back to the agent.
- **API profiles.** Point Claude Code or Codex at CLIProxyAPI, Ollama, OpenRouter, or your own server. CoCo discovers models at `/v1/models` and binds each Keychain entry to its server.
- **Questions and plans.** Answer Claude Code’s `AskUserQuestion` prompts and ACP `elicitation/create` forms in the chat. If the agent withdraws a question, the card closes. Expand a step in `Live Plan` to see what the agent is working on.
- **Edits and commands.** Review each edit as an inline diff and read command output as it streams in. Collapsed diffs still show how many lines changed. Notices replace secrets with `[hidden]`.
- **AppKit transcript.** `TranscriptHost` limits how much of the timeline it lays out and prepares text ahead of display. File links and actions have their own hit targets. Code blocks use syntax highlighting, and inline Git graphs show where branches merge. Failed commands offer an `Ask to fix` prompt. Metal and Core Animation progress indicators respect Reduce Motion.
- **Composer.** Type `/` to find commands and skills. Category badges distinguish them in the list. Pick a permission mode (`Ask`, `Edits`, `Plan`, or `Strict`) and handle approvals in the chat. Use the keyboard to pick a model and reasoning effort, queue a message, or steer a running turn. Paste files and images or drop them anywhere on the composer. Drafts save attachment thumbnails. If a send fails, the attachments stay in the composer.
- **Quotes.** Select several passages, add a note to each, and bring them into the composer. Metal animates the selections as they move from the transcript into the draft.
- **Chat toolbar.** Rename the thread or click the context ring to open usage charts in `Context & Usage`. Track cost and limits as the provider reports them. An empty chat shows a usage dashboard. The transcript blurs as it scrolls under the toolbar. A divider marks agent changes. When you switch models, the chat shows both names in a pill.
- **Git review.** The diff card opens over the composer. Compare uncommitted or staged changes, or diff against `main`. Review individual hunks and quote selected code. The `Details` tree on the right groups `Changes`, `Commits`, and `Worktrees` with nested guides and status marks.
- **Chat and Files.** Press `⌘⇧E` to go from `Chat` to `Files`. The sidebar turns into the project’s file tree, the middle into a native editor with tabs, and the chat moves to `Details` with its draft and running turn. Edits save half a second after you stop typing. When an agent writes the file you’re editing, CoCo merges both sides line by line and asks only about lines you both changed. What the agent wrote lights up for a few seconds, and each change has its own `Undo` (`⌘⌥Z`), which leaves the rest of the file alone. To comment on lines, press `⌘⌥C` or the `+` beside a line. Send the comment at once, or add it to your next message with others. The answer appears under the lines as it streams in, and in the chat. In `Chat`, a file link opens a read-only preview at its line, and `Open in Editor` takes you to the same line in `Files`.
- **Living Glass Sidebar.** The sidebar groups threads by project and flags chats that need a reply. Search the tree or filter by `Status`, `Provider`, or `Last active`. Pinned and archived chats have their own sections, and whole projects can be pinned, archived, or renamed in place. Hovering highlights a branch, and the selection follows the tree indentation. Only the active window animates the lights, with a limit on how many can run at once.
- **Settings (`COCO-008`).** Search the `NavigationSplitView` sidebar with `⌘F`. Use the sliding segmented controls to set defaults for `This Mac` or override them per project. `Reset` clears an override in one click. Provider setup keeps `Advanced` options collapsed. MCP settings warn when a secret's destination changes. Permissions use plain language, and diagnostics redact sensitive values.
- **Onboarding and themes.** CoCo finds local CLIs and walks you through sign-in, workspace folders, and MCP setup. Preview all six themes in light or dark mode (`Graphite`, `Tokyo Night`, `Nord`, `Monokai`, `Gruvbox`, and `Solarized`). A glass droplet animation leads into the first chat.
- **Local storage.** CoCo writes projects, threads, messages, drafts, and usage records atomically to JSON files with `0600` permissions. It stores secrets in the macOS Keychain. Active turns keep running when you switch chats.
- **Updates.** [Sparkle 2](https://sparkle-project.org) checks the [GitHub release feed](https://github.com/eliorodr2104/CoCo/releases/latest/download/appcast.xml) once a day. The toolbar shows download progress, speed, and signature verification. You choose when to restart. CoCo sends no system profile. To set up signing, see [packaging/updates](packaging/updates/README.md).
- **Installer cleanup.** When you launch CoCo from `Applications`, it offers to eject the disk image and move the DMG to the Trash.
- **Tests.** `CoCoTests` mirrors the source tree. For v0.1.2, the suite covers 1,752 tests across 311 suites (6 opt-in live suites).

## Why CoCo

When an agent says it fixed a bug, the next thing you want to see is the diff. CoCo keeps the conversation open while you follow changes by folder, inspect a hunk, or check the commit graph. You can quote the lines you want the agent to revisit and send them back in the same thread.

CoCo is written in Swift with SwiftUI, AppKit, and Metal. AppKit handles text layout and scrolling in the transcript without a bundled browser.

Your existing CLI logins work in CoCo. You can switch providers mid-conversation without a separate CoCo account or a markup on tokens.

The Git inspector, commit graph, worktree views, and file editor are available now. M3 also tracks the in-app PTY terminal.

## Philosophy

When you review a change, you should be able to tell what you’re approving and where it will run. CoCo ties each permission request to a project and a turn. If a change needs another pass, you can quote the exact lines you want to discuss.

## Technical Details

<details>
<summary><strong>Supported agent bridges (ACP, CLI &amp; CLIProxyAPI)</strong></summary>

<br>

All bridges implement `ProviderClientProtocol` (`CoCo/Core/ACP/ProviderClientProtocol.swift`). `ProviderRegistry` picks the bridge for each profile. `ACPClient`, `CodexAppServerClient`, and `CodexLimitsReader` share `JSONRPCPeer`.

| Provider | Bridge | Default Command | Auth / Login | MCP Injection |
| --- | --- | --- | --- | --- |
| Antigravity (`antigravity`) | `.acp` (`ACPClient`) | `agy acp` | `agy acp --login` | `session/new` (`mcpServers`) |
| Claude Code (`claudeCode`) | `.claudeCLI` (`ClaudeSessionClient`) | `claude --print --verbose --input-format=stream-json --output-format=stream-json` | `claude` | `mcp_set_servers` over standard input |
| Codex (`codex`) | `.codexCLI` (`CodexAppServerClient`) | `codex app-server` | `codex login` | `thread/start` (`config.mcp_servers`), alongside servers in the Codex configuration |
| Gemini (`gemini`) | `.acp` (`ACPClient`) | `gemini --acp` | Provider CLI login | `session/new` (`mcpServers`) |
| OpenCode / Mistral / Kimi | `.acp` (`ACPClient`) | Profile-configured | Provider CLI login | `session/new` (`mcpServers`) |
| API profiles (CLIProxyAPI, Ollama, OpenRouter, custom) | `.claudeCLI` or `.codexCLI`. `CLIProxyClient` queries `/v1/models` | `claude` or `codex app-server` with a loopback `http://` or remote `https://` server | Optional Keychain API key bound to `scheme://host:port`, passed to the CLI only through its environment | Same as the selected bridge |

For API profiles, CoCo sets `CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST=1` for Claude Code or selects `modelProvider: "coco_proxy"` for Codex. Settings lists OpenAI API and Anthropic API as placeholders. Direct API support is planned for M5. See [docs/onboarding/ACP_SETUP.md](docs/onboarding/ACP_SETUP.md) for executable search paths, capability flags, permissions, and verification notes.

</details>

<details>
<summary><strong>Architecture &amp; engineering constraints</strong></summary>

<br>

The app has a fixed set of source directories under `CoCo/`.

```text
CoCo/
  Core/            Protocols, transport contracts, line merge, layout & motion utilities
  Engine/          ACP/CLI clients, CLIProxyAPI, Git, file editing, persistence, onboarding & settings services
  Models/          Sendable value types and domain models
  Views/           SwiftUI shells, AppKit transcript, composer, editor, inspector, sidebar, onboarding, settings
  Components/      Reusable native surfaces, Metal shaders, icons, motion views
  Assets.xcassets/ Themes, syntax palettes, provider marks
  AppIcon.icon/    Native Icon Composer bundle (frameless editor, concentric continuous curves)
CoCoTests/         Unit tests mirroring CoCo/ (1,752 tests)
CoCoUITests/       UI tests mirroring CoCo/
packaging/
  dmg/             Graphite horizon installer background & layout scripts
  icon/            Deterministic icon generator & SVG layers
docs/
  onboarding/      Bridge matrix, discovery, auth & verification guide
  roadmap/         Architecture roadmap & launch playbook
  issues/          Milestone backlog (COCO-001 … COCO-022)
```

[AGENTS.md](AGENTS.md) covers the project conventions.

- The project defaults to `MainActor` isolation with `SWIFT_APPROACHABLE_CONCURRENCY = YES` and `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`. Mark pure models and off-main helpers `nonisolated` and `Sendable`.
- Keep one type per file. Split large types into `Type+Part.swift` extensions.
- Create concrete services only in the composition root (`MyApp`, `ShellModel`, or `AppServices`).
- Guard AppKit code with `#if os(macOS)`.
- The release workflow (`.github/workflows/release-dmg.yml`) builds the DMG on `xcode-27` arm64 runners and sets up `MetalToolchain` automatically.
- Sparkle checks the EdDSA signature of each update before installation. Starting with v0.0.3 → v0.0.4, CI can build signed binary patches (`.delta`) with `generate_appcast --delta-compression lzma`.

</details>

<details>
<summary><strong>Memory profiling findings</strong></summary>

<br>

- **Leaks.** Once the Release build settled, `leaks` reported **0 leaks for 0 bytes** across 219,132 malloced nodes.
- **Window creation.** Metal, Core Animation, and Liquid Glass allocated the initial window backing surfaces (`CA::OGL::new_metal_context`). Unmapped graphics memory dropped from 54 MB to 2.6 MB and `IOSurface` memory from 28 MB to 13 MB within about 10 seconds.
- **Metal archive.** `MallocStackLogging` and `malloc_history` traced a single 19 MB `Malloc Large` region to Apple's Metal binary archive loader (`-[_MTLBinaryArchive loadFromURL:error:]`).

</details>

<details>
<summary><strong>Roadmap (M1–M7)</strong></summary>

<br>

[docs/issues/INDEX.md](docs/issues/INDEX.md) tracks seven milestones.

1. **M1 · Foundations, Toolbar & Provider Hub** *(in progress)* covers test targets, MCP management, onboarding, durable storage, workspace identity, attachments, toolbar usage charts, `CLIProxyAPI` discovery, the app icon, DMG packaging, and signed updates.
2. **M2 · Sidebar UI/UX Rework** *(done)* added the Living Glass tree, a selection capsule aligned with each node, a pill-shaped search field, compact filters, alerts for waiting chats, and `Pinned` and `Archived` sections.
3. **M3 · File Inspector & In-App Terminal** *(in progress)* covers the `Chat | Files` workspace with its native editor and file tree (`COCO-016`) and a PTY terminal.
4. **M4 · Settings UI/UX Rework** *(done)* added native macOS settings, sliding segmented controls, scope and override badges, guided provider and MCP setup, and clearer permissions and diagnostics (`COCO-008`).
5. **M5 · Real Provider Chat, Direct APIs & Proxy** *(in progress)* routes API profiles through Claude Code and Codex. Live server verification and direct `OpenAI API` and `Anthropic API` support remain open.
6. **M6 · Multi-Agent UI/UX & Orchestration** *(backlog)* covers monitoring parallel agents, tracking delegated tasks, routing permissions, comparing providers, and handing off work (`COCO-021`).
7. **M7 · Power Features & Productivity** *(backlog)* includes transcript search (`⌘F`), worktree and PR views, reusable prompts and skills, a command palette (`⌘K`), context compaction, and an opt-in preview.

See [docs/roadmap/ARCHITECTURE_AUDIT.md](docs/roadmap/ARCHITECTURE_AUDIT.md) for design decisions and [docs/roadmap/LAUNCH_PLAYBOOK.md](docs/roadmap/LAUNCH_PLAYBOOK.md) for distribution plans.

</details>

## Building, Testing & Contributing

### Build from source

CoCo targets **macOS 26.0+**. The project uses Xcode 27's `project.xcproj` format.

1. Clone the repository and open `CoCo.xcodeproj` in **Xcode 27+**. The first time, Xcode fetches the packages, about 300 MB. It may also ask whether you trust the SwiftLint plug-in that comes with CodeEditTextView.
2. If the Metal toolchain is missing, run `xcodebuild -downloadComponent MetalToolchain`.
3. Select the `CoCo` scheme and run the app. Automatic signing is enabled. Set `DEVELOPMENT_TEAM` to your team in Xcode if needed.
4. On first launch, CoCo checks which CLIs are ready (`claude`, `codex`, `agy`, `gemini`) and guides you through workspace folders, permissions, MCP servers, and theme selection.

### Running tests

Give the test runner a separate home directory to keep it from writing to your app data in `~/Library/Application Support/CoCo/`.

```sh
TEST_RUNNER_CFFIXED_USER_HOME="$PWD/.build/home" \
  xcodebuild test -project CoCo.xcodeproj -scheme CoCo -destination 'platform=macOS' -skipPackagePluginValidation -onlyUsePackageVersionsFromResolvedFile -only-testing:CoCoTests
```

For v0.0.3, separate live checks covered `claude 2.1.353`, `codex 0.179.0`, and `agy 1.5.30`. The test Mac didn’t have `gemini`, `opencode`, `kimi`, or `mistral` installed. We didn’t run `CoCoUITests` or check every new screen with Reduce Motion and VoiceOver.

### Contributing

Read [AGENTS.md](AGENTS.md) and [docs/issues/README.md](docs/issues/README.md) for project layout, concurrency rules, and verification steps. Keep each PR focused and free of new compiler warnings. Leave local paths, credentials, and `xcuserdata/` out of commits.

## License

[GNU Affero General Public License v3.0 (AGPL-3.0)](LICENSE), Copyright © 2026 Eliomar Rodriguez.

Third-party packages in the app, with their notices under `Settings > About`:

- MIT: [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), [Sparkle](https://github.com/sparkle-project/Sparkle), [CodeEditTextView](https://github.com/CodeEditApp/CodeEditTextView), and [tree-sitter](https://github.com/tree-sitter/tree-sitter) with its grammars for [Swift](https://github.com/alex-pinkus/tree-sitter-swift), [C](https://github.com/tree-sitter/tree-sitter-c), and [JSON](https://github.com/tree-sitter/tree-sitter-json).
- BSD 3-Clause: [SwiftTreeSitter](https://github.com/tree-sitter/swift-tree-sitter), [TextStory](https://github.com/ChimeHQ/TextStory), and [Rearrange](https://github.com/ChimeHQ/Rearrange).
- Apache 2.0: [swift-collections](https://github.com/apple/swift-collections).
- Unicode License: the [ICU](https://github.com/unicode-org/icu) headers inside tree-sitter.
