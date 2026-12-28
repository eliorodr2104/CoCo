# CoCo issue index

[Conventions](README.md) · [Template](TEMPLATE.md) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Roadmap and active milestone tracking for CoCo. Dependencies and acceptance details live in individual issue files.

## M1 · Foundations, Toolbar & Provider Hub *(in progress)*

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-001](COCO-001-test-targets.md) | Deterministic ACP, projection, transcript, composer, quote, and Git graph tests (518+ tests passing) | Done | P0 | testing, acp, transcript | 5 |
| [COCO-002](COCO-002-provider-discovery.md) | Discover local agents and edit launch profiles in Settings | In Progress | P1 | providers, settings | 3 |
| [COCO-003](COCO-003-session-readiness.md) | Verify session readiness and rebuild closed transports | In Progress | P0 | acp, providers, reliability | 5 |
| [COCO-004](COCO-004-diagnostics.md) | Explain failures and offer a redacted connection inspector | In Progress | P1 | acp, privacy, reliability | 3 |
| [COCO-005](COCO-005-mcp-manager.md) | Manage effective MCP servers by project and bridge | Done | P1 | mcp, settings, privacy | 5 |
| [COCO-006](COCO-006-approval-policy.md) | Scope permission replies and remember explicit rules (Batch 1 audit hardening done; live E2E pending) | In Progress | P0 | permissions, acp, privacy | 5 |
| [COCO-007](COCO-007-onboarding.md) | Onboarding wizard with discovery, MCP setup, theme picker, and Metal departure | Done | P1 | onboarding, providers | 3 |
| [COCO-009](COCO-009-live-catalogue.md) | Live model/effort forwarding on CLI & ACP sessions (real `Stop` and effort flags wired) | In Progress | P1 | providers, acp, composer | 5 |
| [COCO-010](COCO-010-accessible-appearance.md) | Adaptive Light/Dark themes (`Graphite`, `Tokyo Night`, `Nord`, `Monokai`, `Gruvbox`, `Solarized`), contrast fixes, Reduce Motion/Transparency | In Progress | P1 | accessibility, design, transcript | 3 |
| [COCO-011](COCO-011-durable-history.md) | Durable JSON persistence for projects, threads, messages, events, drafts, and usage ledger | Done | P0 | storage, workspaces | 5 |
| [COCO-012](COCO-012-workspace-identity.md) | Restore workspace folders, isolate drafts, and run turns in background per thread | Done | P1 | workspaces, storage, permissions | 3 |
| [COCO-013](COCO-013-session-continuity.md) | Resume, fork, and switch provider with an inline provider-handoff divider (old logo morphing to new logo) | In Progress | P1 | providers, acp, storage, transcript | 5 |
| [COCO-015](COCO-015-image-prompts.md) | Structured attachment previews, persistent draft thumbnails, and real delivery to Claude/Codex/ACP (pasted images retained on failure) | Done | P1 | attachments, acp, privacy | 5 |
| — | Chat toolbar rework (clean title, curated controls, live provider usage indicator/popover, scroll blur) | Done | P1 | toolbar, design, usage | 3 |
| — | CLIProxyAPI endpoint configuration, Keychain binding, and `/v1/models` discovery (minimal Settings wiring) | Done | P1 | providers, settings | 3 |
| — | Empty-chat dashboard review (hierarchy, real limits/usage, toolbar harmony) | Done | P1 | usage, design | 3 |
| — | App icon (`CoCo/AppIcon.icon`, frameless editor R), `com.reix.coco` bundle ID, unsigned DMG CI, auto-eject | Done | P1 | release, design | 3 |

## M2 · Sidebar UI/UX Rework *(done)*

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| — | Promote M2 living glass tree, node-aligned selection capsule, pill search bar, compact filter boxes, and Pinned/Archived sections into real `SidebarView` | Done | P1 | sidebar, design | 5 |

## M3 · File Inspector & In-App Terminal *(in progress)*

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-016](COCO-016-file-inspector.md) | `Chat \| Files` workspace: native tabbed editor with auto-save and line-by-line merging, undo of each change an agent makes, comments on lines with the answers under them, project file tree, and quick preview of file links | In Progress | P1 | editor, transcript, permissions | 5 |
| — | Native in-app PTY terminal enabling the Run action in error command boxes | Backlog | P1 | terminal, transcript | 5 |

## M4 · Settings UI/UX Rework *(done)*

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-008](COCO-008-settings-scope.md) | Native macOS Settings shell with CoCo polish, sliding segmented picker, scope/override badges, guided Providers & MCP, plain-language Permissions & Diagnostics | Done | P1 | settings, workspaces, design | 5 |

## M5 · Real Provider Chat, Direct APIs & Proxy

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| — | API profiles (`CLIProxyAPI`, `Ollama`, `OpenRouter`, custom) routed through the Claude and Codex clients; live end-to-end verification against real servers remains | In Progress | P1 | providers, api, testing | 8 |

## M6 · Multi-Agent UI/UX & Orchestration

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-021](COCO-021-delegated-tasks.md) | Native multi-agent UI/UX: live parallel agent overview, delegated task status, permission routing, provider comparison and handoff | Backlog | P2 | orchestration, permissions, workspaces, design | 5 |

## M7 · Power Features & Productivity

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-017](COCO-017-transcript-find.md) | Search full conversation history (`⌘F`) and jump to matches | Backlog | P2 | search, transcript, storage | 3 |
| [COCO-014](COCO-014-worktrees-diffs.md) | Isolate Git worktrees, per-turn diffs, and review/PR views | Backlog | P2 | git, workspaces | 5 |
| [COCO-018](COCO-018-composer-prompts.md) | Insert reusable prompts and discover provider skills | Backlog | P2 | composer, providers | 3 |
| [COCO-019](COCO-019-commands.md) | Route a command palette (`⌘K`) and full keyboard shortcuts | Backlog | P2 | keyboard, search, accessibility | 3 |
| [COCO-020](COCO-020-context-actions.md) | Compact or start a fresh provider context explicitly | Backlog | P2 | acp, transcript, providers | 3 |
| [COCO-022](COCO-022-preview.md) | Offer an opt-in project preview with explicit sharing and scheduled/background tasks | Backlog | P3 | preview, privacy, editor | 5 |
