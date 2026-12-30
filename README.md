<h1 align="center">CoCo</h1>

<p align="center"><strong>Edit code alongside your agents in one native macOS app.</strong></p>

<p align="center">CoCo connects to Claude Code, Codex, Antigravity, Gemini, and other ACP-compatible agents. Review diffs as they come in, approve actions in the chat, or switch agents mid-conversation.</p>

<p align="center">
  <a href="https://github.com/eliorodr2104/CoCo/releases/tag/v0.1.3"><img src="https://img.shields.io/badge/Release-v0.1.3-7C3AED?style=flat-square" alt="Download CoCo v0.1.3" /></a>
  <a href="docs/roadmap/ARCHITECTURE_AUDIT.md"><img src="https://img.shields.io/badge/Docs-Roadmap-0A84FF?style=flat-square" alt="Roadmap and architecture docs" /></a>
  <a href="docs/onboarding/ACP_SETUP.md"><img src="https://img.shields.io/badge/Protocol-ACP%20%7C%20CLI-30D158?style=flat-square" alt="ACP and CLI bridges" /></a>
  <a href="#license"><img src="https://img.shields.io/badge/License-AGPL--3.0-E5484D?style=flat-square" alt="License: AGPL-3.0" /></a>
  <img src="https://img.shields.io/badge/Platform-macOS%2026.0%2B-1D1D1F?style=flat-square&logo=apple&logoColor=white" alt="Platform: macOS 26.0+" />
</p>

## Download

**[CoCo v0.1.3](https://github.com/eliorodr2104/CoCo/releases/tag/v0.1.3)** requires **macOS 26.0 or later** on Apple Silicon.

**Already on v0.0.3–v0.1.2?** Update from the toolbar. CoCo downloads a signed binary patch when one is available.

- **[`CoCo-0.1.3-arm64.dmg`](https://github.com/eliorodr2104/CoCo/releases/download/v0.1.3/CoCo-0.1.3-arm64.dmg)** (12.23 MB) · [SHA-256 checksum](https://github.com/eliorodr2104/CoCo/releases/download/v0.1.3/CoCo-0.1.3-arm64.dmg.sha256)

Save both files in the same folder. From there, verify the disk image.

```sh
shasum -a 256 -c CoCo-0.1.3-arm64.dmg.sha256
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
  Follow a chat from onboarding through tool calls, Git diffs, and Ask to fix. See how to quote text in the composer, check Context &amp; Usage, review Diff &amp; Details, filter the Living Glass Sidebar, configure CLIProxyAPI in Settings, and switch between light and dark themes.<br>
  This recording predates the Files workspace.</sub>
</p>

## Key Features

### Chat | Files

In **v0.1.2**, press `⌘⇧E` to switch from `Chat` to `Files`. The sidebar shows the project tree, the native editor opens in the middle, and the chat moves to `Details`. Switch back without losing your draft, scroll position, or running turn.

- **Open a file from chat.** Click a file link to preview it at the line the agent mentioned. Choose `Open in Editor` to edit that line in `Files`.
- **Edit the same file.** CoCo saves half a second after you stop typing. If the agent edits the file too, CoCo runs a three-way merge line by line. For each conflict, choose `Accept Agent` or `Keep Mine` on the inline card.
- **Undo one change.** A neon outline in the agent’s color marks each new block. Put the caret in a block and press `⌥⌘Z` to undo just that hunk. Your edits elsewhere stay put.
- **Comment on lines.** Select code and press `⌥⌘C`, or click the `+` in the gutter. CoCo quotes the lines with your note. Send it now or collect several comments in your next message. The reply streams under the code and in chat.
- **Find and replace.** With the editor focused, `⌘F` searches the file and `⌥⌘F` opens Replace. Elsewhere in the workspace, `⌘F` searches the sidebar.

### Agents and chat

- **Setup.** CoCo finds local CLIs and guides you through sign-in, project folders, and MCP servers. Point Claude Code or Codex at CLIProxyAPI, Ollama, OpenRouter, or your own server. CoCo lists models from `/v1/models` and binds each Keychain entry to its server.
- **Composer.** Type `/` to find commands and skills. Pick a model, reasoning effort, and permission mode (`Ask`, `Edits`, `Plan`, or `Strict`). Queue a message or steer a running turn. Paste or drop files and images. If a send fails, the attachments stay in the draft.
- **Questions and plans.** Answer Claude Code’s `AskUserQuestion` prompts and ACP forms in chat. Expand a step in `Live Plan` to see what the agent is working on.
- **Transcript.** Follow streaming command output and review edits as inline diffs. Select several passages to quote, each with its own note. If a command fails, choose `Ask to fix`.
- **Usage.** Click the context ring in the toolbar to see token counts, costs, and limits as the provider reports them. An empty chat shows a usage dashboard.

### Projects, Git, and the terminal

- **Living Glass Sidebar.** Filter chats by `Status`, `Provider`, or `Last active`. The sidebar flags chats that need a reply. Active turns keep running when you switch chats.
- **Projects.** Right-click a project to pin it, archive it, rename it, or choose `Copy Path`. On a Force Touch trackpad, press firmly on the name to edit it in place.
- **Git review.** Compare uncommitted or staged changes, or diff against `main`. Open a diff over the composer and quote lines from a hunk. In `Details`, browse the commit graph or create and remove worktrees.
- **Terminal.** Open a shell in the project folder. Dock it in `Details` or keep it on a floating card. Click `Run` under a suggested fix to run that command in its own terminal. If you have a Nerd Font installed, CoCo uses it for terminal icons.

### Settings and updates

- **Settings.** Press `⌘F` in Settings to find an option. Set defaults for `This Mac` or override them per project. `Reset` clears an override. Choose the send key in `Shortcuts`, find local folders in `Projects`, or set the default comparison in `Git & Worktrees`.
- **Permissions.** Review saved rules and redacted connection events in `Permissions & Diagnostics`. MCP settings warn you when a secret’s destination changes. `Browser` shows how web links open.
- **Local storage.** CoCo writes projects, threads, messages, drafts, and usage records atomically to JSON files with `0600` permissions. Secrets go in the macOS Keychain.
- **Updates.** [Sparkle 2](https://sparkle-project.org) checks the [GitHub release feed](https://github.com/eliorodr2104/CoCo/releases/latest/download/appcast.xml) daily. Check manually in `About` or follow the download in the toolbar. You choose when to restart. CoCo sends no system profile.
- **Installer cleanup.** When you launch CoCo from `Applications`, it offers to eject the disk image and move the DMG to the Trash.

## New in v0.1.3

See the full release notes in [packaging/updates/0.1.3.txt](packaging/updates/0.1.3.txt).

- **Tabs.** Click a file once in the file tree to open it in the current tab, or double-click it to open a new one. Pinned tabs and tabs with unsaved changes are never replaced. With one tab, the bar stays hidden. With more, tabs expand to fill the bar, then scroll when space runs out. A glass pill marks the active tab.
- **Quick Open and Go to Line.** An empty editor shows a Spotlight-style glass panel with up to eight recent files per project. Type to search, or press `⌃G` in an open file and enter a line number or `line:column` to preview the code before you jump.
- **File tree.** Right-click to create a file or folder, rename it in place, duplicate it, or move it to the Trash. Force Touch also starts a rename. Copy a full or relative path, reveal the item in Finder, or choose `Open in New Tab` for a file.
- **Open in Xcode.** Send the selected item to Xcode or choose `Open Project in Xcode`. CoCo looks for a workspace or project in the root folder and one level down.
- **Open With.** Choose an installed editor or `Default App`. If opening the file with its default app could run it, CoCo reveals it in Finder.
- **Git in the file tree.** Right-click a changed file or folder to `Stage`, `Unstage`, `Discard Changes`, or `Show Changes in Details`. CoCo asks before discarding unstaged edits.
- **Find and Replace.** Matches glow briefly when they appear. Their outlines stay visible around the selection. The search bar expands to show the replacement field and two neutral, bordered buttons, `Replace` and `All`.
- **Shortcuts.** Customize 16 editor shortcuts in `Settings > Shortcuts`. Defaults follow Xcode 27 for actions such as toggling a line comment (`⌘/`), duplicating a selection (`⌘D`), and moving between tabs (`⇧⌘[` and `⇧⌘]`).
- **Appearance.** Switch the live preview between `Editor` and `Chat` in light or dark mode. Pick Graphite, Tokyo Night, Nord, Monokai, Gruvbox, or Solarized from the radial palette. A gradient sweeps out from the selected swatch.
- **Editor preferences.** In the same pane, set tab width, soft wrap, line numbers, and invisibles. Turn on ligatures for fonts such as JetBrains Mono or Fira Code.

## Benchmarks

In [v0.1.2](packaging/updates/0.1.2.txt), `Details` uses AppKit’s `NSSplitView`. During divider drags, the app drew about twice as many frames in `Chat` and 70% more in `Files`. When opening and closing `Details`, the toolbar stayed aligned with the divider in every recorded frame.

### Earlier M4 measurements

The tables below predate the editor. They cover a **Release** build of `CoCo.app` on an **Apple M4 with 16 GB of RAM**, running **macOS 27.3 (26C62)** with **Xcode 27.3 (27C47)**. The app ran with an isolated temporary `HOME` and made no live provider calls.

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

## Why CoCo

When an agent says it fixed a bug, the next thing you want to see is the diff. Open it over the composer, quote a line, and ask for another pass. If you already know the fix, edit the file while the agent keeps working.

Your existing CLI logins work in CoCo. You can switch providers mid-conversation without a separate CoCo account or a markup on tokens.

## Philosophy

You should be able to tell what you’re approving and where it will run. CoCo ties each permission request to a project and a turn.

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

CoCo is written in Swift with SwiftUI, AppKit, and Metal. AppKit handles text layout and scrolling in the transcript. The native editor uses `CodeEditTextView` and `SwiftTreeSitter` with bundled Swift, C, and JSON grammars.

- **Autosave.** `FileWriteGate` uses a `Mutex` to queue saves per file. A write to one file doesn’t hold up another. `LineMerge` compares the last shared text, the editor buffer, and the file on disk.
- **Code comments.** Comments and transcript quotes use the same `MessageQuote` type. A code comment also tracks its lines as you edit.
- **Sidebar.** Project groups sit 8 pt apart. On `main`, menus use `.labelStyle(.titleAndIcon)` and `.tint(.primary)` to keep symbols visible in the text color on macOS 27.
- **Tabs on `main`.** `MetalBlurText` animates the filename as one file replaces another in a tab. With Reduce Motion on, the name changes immediately.

**Selected paths on `main`**

```text
CoCo/
  MyApp.swift          App entry point
  Core/                Protocols, system integration, layout and motion
    Editor/            Line diffs, three-way merge and hunk history
  Engine/              Agent clients, Git, terminal, storage and updates
    Editor/            Documents, file access, search, comments and recent files
  Models/              Sendable value types
    Editor/            Files, selections, conflicts and agent changes
  Views/
    Conversation/      Transcript, composer, diffs, inspector and terminal
    Editor/            Native editor, tabs, Quick Open and Go to Line
    Settings/
      Appearance/      Editor and chat previews, theme palette
      Shortcuts/       Shortcut recorder and bindings
    Shell/             Workspace modes, toolbar and Details split view
    Sidebar/
      Files/           File tree, context menu and file operations
      Project/         Project actions and Force Touch rename
  Components/          Shared views, Metal shaders and icons
    Spotlight/         Glass search panel, results and hints
  Assets.xcassets/     Themes, syntax palettes and provider marks
  AppIcon.icon/        Icon Composer bundle
CoCoTests/             Unit tests and opt-in live suites
CoCoUITests/           UI tests
packaging/
  app/                 App information property list
  dmg/                 Installer background and layout
  icon/                Icon generator and SVG layers
  updates/             Release notes and Sparkle setup
scripts/               DMG, appcast and signing tools
docs/
  assets/              Walkthrough thumbnail
  issues/              Milestone backlog and acceptance criteria
  onboarding/          Agent setup and live checks
  providers/           CLIProxyAPI setup
  roadmap/             Architecture audit and launch playbook
```

[AGENTS.md](AGENTS.md) covers the project conventions.

- The project defaults to `MainActor` isolation with `SWIFT_APPROACHABLE_CONCURRENCY = YES` and `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`. Mark pure models and off-main helpers `nonisolated` and `Sendable`.
- Keep one type per file. Split large types into `Type+Part.swift` extensions.
- Create concrete services only in the composition root (`MyApp`, `ShellModel`, or `AppServices`).
- Guard AppKit code with `#if os(macOS)`.
- The [release workflow](.github/workflows/release-dmg.yml) strips debug symbols from the arm64 Release build on an `xcode-27` runner and archives the `.dSYM` separately.
- Sparkle verifies the EdDSA signature before installing an update. CI can generate signed `.delta` patches for up to three previous releases. See [update signing](packaging/updates/README.md).

</details>

<details>
<summary><strong>Memory profiling from the earlier M4 benchmarks</strong></summary>

<br>

- **Leaks.** Once the Release build settled, `leaks` reported **0 leaks for 0 bytes** across 219,132 malloced nodes.
- **Window creation.** Metal, Core Animation, and Liquid Glass allocated the initial window backing surfaces (`CA::OGL::new_metal_context`). Unmapped graphics memory dropped from 54 MB to 2.6 MB and `IOSurface` memory from 28 MB to 13 MB within about 10 seconds.
- **Metal archive.** `MallocStackLogging` and `malloc_history` traced a single 19 MB `Malloc Large` region to Apple's Metal binary archive loader (`-[_MTLBinaryArchive loadFromURL:error:]`).

</details>

## Roadmap

**v0.1.3** ships with the [native editor](#key-features), inline code review, Git worktrees, a docked or floating terminal, unified Appearance and editor preferences, Spotlight quick-open, and unified language icons. See [New in v0.1.3](#new-in-v013) for highlights.

### Planned for v0.2.0

- **Xcode projects.** Discover schemes in `.xcodeproj` and `.xcworkspace` files. Pick a scheme and choose `Run`, `Build`, or `Test` from the sidebar.
- **Diagnostics.** Show error and warning counts in the toolbar. Color files in the tree by severity.
- **Swift editing.** Connect to `sourcekit-lsp` over JSON-RPC for autocomplete and diagnostics. Add semantic highlighting for SwiftUI and an AppKit completion popover rendered with Metal.

<details>
<summary><strong>Milestones (M1–M7)</strong></summary>

<br>

The [issue index](docs/issues/INDEX.md) tracks work across releases.

1. **M1 · Foundations and providers.** Onboarding, storage, attachments, and MCP management have shipped. Provider readiness, recovery, and permission checks remain open.
2. **M2 · Sidebar.** Shipped the project tree, chat filters, and pinned and archived sections.
3. **M3 · Files and terminal.** Both have shipped. [Remaining checks](docs/issues/COCO-016-file-inspector.md) cover live replies to code comments across providers, accessibility in the signed app, and typing and scrolling at 120 Hz.
4. **M4 · Settings.** Shipped per-project overrides, guided provider setup, and diagnostics.
5. **M5 · APIs and proxies.** API profiles use the Claude Code and Codex bridges. Live server checks and direct OpenAI and Anthropic API support remain open.
6. **M6 · Delegated tasks.** Track parallel agents, route approvals, compare providers, and hand off work.
7. **M7 · Productivity.** Search full transcripts, review diffs by turn, inspect pull requests, save prompts, and open a command palette. Context compaction and an opt-in project preview are also planned.

See the [architecture audit](docs/roadmap/ARCHITECTURE_AUDIT.md) and [launch playbook](docs/roadmap/LAUNCH_PLAYBOOK.md).

</details>

## Building, Testing & Contributing

### Build from source

CoCo targets **macOS 26.0+**. The project uses Xcode 27's `project.xcproj` format.

1. Clone the repository and open `CoCo.xcodeproj` in **Xcode 27+**. The first time, Xcode fetches the packages, about 300 MB. It may also ask whether you trust the SwiftLint plug-in that comes with CodeEditTextView.
2. If the Metal toolchain is missing, run `xcodebuild -downloadComponent MetalToolchain`.
3. Select the `CoCo` scheme and run the app. Automatic signing is enabled. Set `DEVELOPMENT_TEAM` to your team in Xcode if needed.
4. On first launch, CoCo checks which CLIs are ready (`claude`, `codex`, `agy`, `gemini`) and guides you through workspace folders, permissions, MCP servers, and theme selection.

### Running tests

**v0.1.2** had **1,752 tests across 311 suites**, including 6 opt-in live suites.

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

The logos of the languages, on files and code blocks:

- CC0 1.0: [Simple Icons](https://github.com/simple-icons/simple-icons) 16.42.0, and 13.21.0 for CSS, Docker, and Perl.
- MIT: [Devicon](https://github.com/devicons/devicon) 2.18.0, for C#, JavaScript, NixOS, Objective-C, PHP, R, Ruby, Rust, Vue, WebGPU, and Zig.

Many are without the badge they come in, and all are framed to weigh the same.

The logos are trademarks of their owners, who do not endorse CoCo.
