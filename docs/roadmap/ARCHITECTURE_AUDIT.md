# CoCo V1 · Architecture and Product Roadmap

21 December 2026 · [Milestone index](../issues/INDEX.md) · [Issue conventions](../issues/README.md) · [Launch playbook](LAUNCH_PLAYBOOK.md)

**Core recommendation.** Prove one complete, cancellable turn inside a deliberately chosen folder before expanding the provider picker. Make clear which agent will run, what it can do, what context it receives, and how to recover if it stops. Preserve CoCo's native reading experience while surfacing those decisions at the point of use.

**Scope note.** Architecture findings below come from inspecting the local CoCo source tree, project settings, and CLI adapters. Automated test targets now live alongside the app, and live qualification results are tracked separately in [ACP setup](../onboarding/ACP_SETUP.md). Priorities and sequencing below represent the proposed roadmap.

## How a turn travels

### Target orchestration model

For a local-first macOS coding client, four ownership boundaries keep turns predictable without requiring a remote server:

1. **Choose execution context.** The workspace owns files, Git state, terminals, credentials, and provider processes. The app coordinates access explicitly per selected folder instead of implicitly falling back to `$HOME`.
2. **Select a concrete instance.** A provider family describes a driver. A configured profile identifies an executable path, account context, capability flags, and session namespace. Adapters normalize streaming events and capabilities while isolating CLI-specific quirks.
3. **Record intent before effects.** Persist outgoing messages, session bindings, receipts, and thread state together before launching external side effects. Keep durable projections separate from bounded event replay so history stays intact across upgrades and restarts.
4. **Distinguish reply, checkpoint, and settlement.** A provider can finish streaming while a tool approval, background child, or workspace diff remains unresolved. The app owns settlement so reopening a thread never guesses state from the last visible message.

A single app-owned coordinator, provider registry, and durable store cover these boundaries cleanly for a native Mac app: no bundled web server, remote auth daemon, or distributed event bus required.

### CoCo V1 layer map

| Layer | Current responsibility | Architectural note |
| --- | --- | --- |
| App and shell | [MyApp](../../CoCo/MyApp.swift) opens the app and its one main window. [ShellModel](../../CoCo/Views/Shell/ShellModel.swift) wires the sidebar, conversation store, workspace opener, permission bridge, registry, and view models once, reads and saves the history, and outlives the window. [ShellView](../../CoCo/Views/Shell/ShellView.swift) only shows it. [AppDelegate](../../CoCo/Core/System/AppDelegate.swift) saves and ends the agents before quitting. | Keep concrete service construction strictly in the composition root so Settings, onboarding, and main windows share the same live state. |
| Core | [ACPTransport](../../CoCo/Core/ACP/ACPTransport.swift) carries lines, [ProviderClientProtocol](../../CoCo/Core/ACP/ProviderClientProtocol.swift) defines connection, session, prompt, cancel, and permission replies. [ConversationWriting](../../CoCo/Core/Conversation/ConversationWriting.swift) and [ConversationWindowSource](../../CoCo/Views/Conversation/Transcript/Source/ConversationWindowSource.swift) separate writes from bounded reads. | Extend these seams for testing and typed error reporting on disk failure. |
| Engine | [ProviderRegistry](../../CoCo/Engine/ACP/Registry/ProviderRegistry.swift) caches one client per provider. [ACPClient](../../CoCo/Engine/ACP/Clients/ACPClient.swift) speaks ACP and [CodexAppServerClient](../../CoCo/Engine/ACP/Clients/CodexAppServerClient.swift) the Codex app server, both over [JSONRPCPeer](../../CoCo/Engine/ACP/Transport/JSONRPCPeer.swift). [ProviderTurnAdapter](../../CoCo/Engine/ACP/Turns/ProviderTurnAdapter.swift) converts streamed text, thoughts, and tool activity into message snapshots and events. | Keep driver-specific behavior inside adapters. Profile replacement must retire associated sessions and listeners together. |
| Models | [ProviderProfile](../../CoCo/Models/ACP/Provider/ProviderProfile.swift) selects the bridge. [ProviderCapabilities](../../CoCo/Models/ACP/Provider/ProviderCapabilities.swift) models load, image, HTTP, and SSE flags. [ProviderSessionUpdate](../../CoCo/Models/ACP/Session/ProviderSessionUpdate.swift) normalizes events. [ConversationEvent](../../CoCo/Models/Conversation/Transcript/ConversationEvent.swift) represents context changes. | Every modeled capability needs a concrete producer, caller, and visible result before being surfaced as active. |
| Interaction | [ConversationViewModel](../../CoCo/Views/Conversation/ConversationViewModel.swift) appends outgoing messages, connects, reuses or opens sessions, consumes updates, and advances the queue. [ConversationProjection](../../CoCo/Views/Conversation/Transcript/Source/ConversationProjection.swift) and [TranscriptWindow](../../CoCo/Views/Conversation/Transcript/Source/TranscriptWindow.swift) build a bounded timeline. | Preserve message identity and reading position across reload, search, and live streaming. |
| Rendering | [TranscriptHost](../../CoCo/Views/Conversation/Transcript/Host/TranscriptHost.swift) embeds the AppKit transcript. [RowGeometry](../../CoCo/Views/Conversation/Transcript/Rows/Preparation/RowGeometry.swift), [PreparedText](../../CoCo/Views/Conversation/Transcript/Rows/Preparation/PreparedText.swift), and [TranscriptRowView+Drawing](../../CoCo/Views/Conversation/Transcript/Rows/RowView/TranscriptRowView+Drawing.swift) handle hit regions, rich text, and code surfaces. | Keep drawing, text measurement, and selection local to the transcript. Route project tools through the trailing inspector. |

## Provider and protocol review

[ACP](https://agentclientprotocol.com/get-started/architecture) connects a client to an agent over stdio JSON-RPC. Agents can receive MCP server definitions and connect to tool servers. A native CLI wrapper can implement the same Swift protocol without speaking ACP directly; the distinction governs which setup checks, permissions, and payloads are valid.

CoCo starts with explicit local executable paths and shows the resolved binary before launching anything, rather than silently installing third-party executables.

### Bridge matrix

Defaults live in [ProviderProfile](../../CoCo/Models/ACP/Provider/ProviderProfile.swift). Project settings ([project.xcproj](../../CoCo.xcodeproj/project.xcproj)) define hardened runtime and read-only user-selected files. Qualify execution and workspace access in the signed app before promising writes or treating a terminal probe as sufficient.

| Route | Start and continuity | MCP, approvals, and attachments | Priority verification |
| --- | --- | --- | --- |
| Antigravity and Gemini via [ACPClient](../../CoCo/Engine/ACP/Clients/ACPClient.swift) | Presets use `agy acp` and `gemini --experimental-acp`. [StdioACPTransport](../../CoCo/Engine/ACP/Transport/StdioACPTransport.swift) launches the process. [ACPProtocolVersion](../../CoCo/Models/ACP/Protocol/ACPProtocolVersion.swift) requests v1. Uses initialize, `session/new`, prompt, and cancel. | Enabled servers should be filtered against advertised transport flags. Permission callbacks reach the banner. Outgoing image encoding should match advertised capabilities. | Verify negotiated version, advertised methods, session creation, cancellation, and reconnect against real binaries. |
| Claude Code via [ClaudeSessionClient](../../CoCo/Engine/ACP/Clients/ClaudeSessionClient.swift) | Discovery resolves `claude`. One process per chat speaks two-way stream JSON; at most two idle ones stay, and the others resume with their next message. | Starts in the `default` permission mode, so what needs an approval raises a card. MCP servers are sent over standard input, with no temporary file. | Verify turn endings, Stop before a message is read, and distinct HTTP and SSE encoding. |
| Codex via [CodexAppServerClient](../../CoCo/Engine/ACP/Clients/CodexAppServerClient.swift) | Discovery resolves `codex`. One `codex app-server` process holds every chat, each a thread that can be resumed, forked and steered. | Enabled servers go with `thread/start`; SSE is not supported. Commands, file changes and MCP tools that need an approval raise a card. Pictures are sent inline. | Prove effective working folder and runtime policy on both initial and resumed turns. |
| API & local entries | [ModelProvider](../../CoCo/Models/Conversation/Models/ModelProvider.swift) also defines OpenAI API, Anthropic, OpenRouter, and Ollama. | A brand badge or static catalogue provides no evidence of transport readiness. | Show setup or unavailable state until a profile is configured and qualified. |

### Key failure modes to prevent

- **Unsupported inbound calls.** Advertise only the client capabilities implemented by `handleAgentRequest` and validate the negotiated ACP version. [COCO-003](../issues/COCO-003-session-readiness.md)
- **False readiness and wrong directory.** Distinguish *located*, *launched*, *authenticated*, *session established*, and *first reply*. Require a deliberately chosen workspace directory instead of falling back to `$HOME`. [COCO-002](../issues/COCO-002-provider-discovery.md) [COCO-003](../issues/COCO-003-session-readiness.md) [COCO-007](../issues/COCO-007-onboarding.md)
- **Stale stream after failure.** Rebuild transport, client, and update subscription together when a process closes. Bound startup and offer explicit retry without silently replaying an uncertain prompt. [COCO-003](../issues/COCO-003-session-readiness.md) [COCO-004](../issues/COCO-004-diagnostics.md)
- **Last chunk and ownership races.** Key adapters by `(provider, sessionID)` rather than bare session IDs, and ensure the prompt completion path drains the final streamed chunk before tearing down. [COCO-001](../issues/COCO-001-test-targets.md) [COCO-013](../issues/COCO-013-session-continuity.md)
- **Choice without effect.** Prefer advertised [ACP session options](https://agentclientprotocol.com/announcements/session-options-stabilized), honor effective values on dispatch, and fall back to a truthful provider default when options are unavailable. [COCO-009](../issues/COCO-009-live-catalogue.md)

## Setup, authority, and recovery

- **First run.** Start in a clean native split view. Guide the user through picking a discovered profile, inspecting its executable path, copying a login command if needed, and choosing a workspace folder. Reuse the exact same probes in Settings and onboarding. Failed checks keep drafts intact and surface the next action. Never ask users to paste credentials into chat.
- **MCP scoping.** [MCPServerConfig](../../CoCo/Models/ACP/Protocol/MCPServerConfig.swift) supports stdio, HTTP, and SSE. Maintain a global list with project-level overrides and display *inherited*, *disabled*, *unsupported*, and *pending restart* states per entry. Outbound MCP configuration must never grant inbound control over the Mac.
- **Permissions.** Default to asking wherever enforceable. [ProviderPermissionOption](../../CoCo/Models/ACP/Permissions/ProviderPermissionOption.swift), [AgentInteractionBubbleView](../../CoCo/Views/Conversation/Transcript/Rows/Interaction/AgentInteractionBubbleView.swift), and [ProviderPermissionBridge](../../CoCo/Engine/ACP/Turns/ProviderPermissionBridge.swift) coordinate one pending continuation at a time. Show the enforcing party, scope, and exact action. Store local approval rules separately so they remain inspectable and revocable, and invalidate them when identity or scope changes. [COCO-006](../issues/COCO-006-approval-policy.md)
- **Diagnostics and recovery.** Assign retry to a single owner, keep cached conversation history readable offline, and expose sanitized phase/RPC metadata alongside buffered `stderr` with an explicit reconnect button. Strip full payloads, CLI arguments, and private paths from exported reports. [COCO-004](../issues/COCO-004-diagnostics.md)

## Capability matrix

*Present* means a working source path exists. *Partial* identifies a gap between UI and execution. *Open* means no end-to-end flow exists yet.

| Workflow | Design target | Current state | Next step |
| --- | --- | --- | --- |
| Provider setup | Isolated driver state with explicit executable path, account, and options. | Partial: registry and resolver exist; profile editor needs live verification. | Share one registry across windows, verify each bridge, label unsupported entries. [COCO-002](../issues/COCO-002-provider-discovery.md) [COCO-003](../issues/COCO-003-session-readiness.md) |
| Testing and recovery | Deterministic protocol replay fixtures plus single retry owner. | Active: unit and UI test targets exist with injectable transport seams. | Expand offline fixtures and maintain separate signed-app qualification notes. [COCO-001](../issues/COCO-001-test-targets.md) [COCO-004](../issues/COCO-004-diagnostics.md) |
| MCP and policy | Explicit project overrides, bridge-aware transport filtering, revocable approval rules. | Partial: shared config model, divergent bridge support, single banner. | Surface effective scope, unsupported transports, and revocable local policy. [COCO-005](../issues/COCO-005-mcp-manager.md) [COCO-006](../issues/COCO-006-approval-policy.md) |
| Onboarding and defaults | Reopenable setup flow and clear global vs. project inheritance. | Partial: onboarding flow and Settings surfaces exist. | Keep probes identical across both surfaces; show inherited vs. overridden values. [COCO-007](../issues/COCO-007-onboarding.md) [COCO-008](../issues/COCO-008-settings-scope.md) |
| Models and reasoning | Options follow reported session capabilities and persist per draft. | Partial: picker supports effort navigation; dispatch wiring needs parity. | Preserve selection per draft and display effective options before send. [COCO-009](../issues/COCO-009-live-catalogue.md) [COCO-013](../issues/COCO-013-session-continuity.md) |
| Project and thread hierarchy | Grouped projects, priority states, settle/archive lifecycle. | Present for grouping, filtering, and live status callbacks in [SidebarViewModel](../../CoCo/Views/Sidebar/SidebarViewModel.swift). | Separate reply completion from unresolved actions; persist lifecycle cleanly. [COCO-011](../issues/COCO-011-durable-history.md) [COCO-012](../issues/COCO-012-workspace-identity.md) |
| Conversation persistence | Durable projections independent of bounded replay. | Partial: durable store exists alongside in-memory source. | Persist stable IDs, ties, delivery state, and workspace bookmarks; recover without resending. [COCO-011](../issues/COCO-011-durable-history.md) [COCO-012](../issues/COCO-012-workspace-identity.md) |
| Resume, fork, and switch | Distinguish native resume from bounded history handoffs. | Partial: one provider/session pair per conversation. | Offer Resume, Fork, Continue with summary, and Start empty only when meaningful. [COCO-013](../issues/COCO-013-session-continuity.md) |
| Worktrees and review | Separate checkout inspection from turn-attributed diffs and line comments. | Partial: Git changes inspector exists. | Add isolated worktree selection and explicit baseline attribution. [COCO-014](../issues/COCO-014-worktrees-diffs.md) |
| Attachments | Stage bytes once; validated MIME/base64 delivery for capable agents. | Partial: pasteboard intake and shelf UI exist. | Preserve bytes reliably and keep unsupported drafts editable. [COCO-015](../issues/COCO-015-image-prompts.md) |
| File navigation | Open transcript files beside chat in a safe reader/editor drawer. | Present: links open a read-only [FilePreview](../../CoCo/Views/Editor/Document/FilePreview.swift) in `Details`, or a tab of the [editor](../../CoCo/Views/Editor/Document/EditorPane.swift) in `Files` mode. | Qualify VoiceOver and motion settings in the signed app. [COCO-016](../issues/COCO-016-file-inspector.md) |
| Find and jump | Search full history off `MainActor` and jump by stable message ID. | Partial: sidebar filters titles; transcript supports revealing out-of-window IDs. | Index stored text off main thread and decouple results from recycled rows. [COCO-017](../issues/COCO-017-transcript-find.md) |
| Composer and skills | Separate queued follow-ups from live steering; insert templates as editable text. | Partial: draft, reply, queue, strips, and popups exist. | Preserve native IME editing; keep unsupported live steering disabled. [COCO-018](../issues/COCO-018-composer-prompts.md) |
| Keyboard navigation | Remember focus per area and expose an app-wide command palette. | Present for transcript actions, model navigation, and composer shortcuts. | Route `⌘K` per focused window and `⌘F` per active pane; share menu enablement. [COCO-019](../issues/COCO-019-commands.md) |
| Context controls | Explicit compaction, fresh session, and restart after MCP changes. | Partial: [ConversationProjection](../../CoCo/Views/Conversation/Transcript/Source/ConversationProjection.swift) renders context separators. | Distinguish compacting, starting empty, and reconnecting explicitly. [COCO-020](../issues/COCO-020-context-actions.md) |
| Delegation | Independent child lifetimes with scoped approvals and checkout labels. | Open: single foreground reply task and single permission bridge. | Add collapsible child tree, scoped approvals, and independent settlement. [COCO-021](../issues/COCO-021-delegated-tasks.md) |
| Preview | Opt-in isolated preview with user-reviewed sharing before automation. | Open: [RowAction](../../CoCo/Views/Conversation/Transcript/Rows/Parts/RowAction.swift) opens standard links externally. | Keep external navigation default; add isolated opt-in preview later. [COCO-022](../issues/COCO-022-preview.md) |
| Appearance and accessibility | Full Light/Dark parity, Reduce Motion, Reduce Transparency, VoiceOver order. | Partial: adaptive tokens and motion checks exist; Light Mode pass pending. | Audit both appearances across narrow/wide widths and live preference changes. [COCO-010](../issues/COCO-010-accessible-appearance.md) |

## Three core workflows to design end to end

### 1. Returning to a project after switching providers

Preserve the local record intact. Resolve the saved folder and profile, then offer native continuation only when the binding matches. Otherwise preview the exact bounded context that would be transferred, allow editing, or let the user start empty. Never forward old attachments to a new provider automatically, and mark missed messages clearly when returning to a previous provider.

### 2. Reviewing an agent change

Start from a file link in the reply, preserve the current reading anchor, open the matching checkout in the inspector, and let the user quote a line range back into the composer. Clearly distinguish working-tree changes from changes attributable to a single turn; a tool mentioning a file path is not proof of authorship. Defer automatic rollback until Git state and provider context can be reconciled together.

### 3. Waiting on parallel work

Make two concurrent child tasks safe before attempting complex pipelines. Display the responsible child and checkout on every approval request, enforce the parent's permission ceiling, and keep unresolved children visible after the parent finishes replying. Defer scheduled pipelines and remote execution.

## Native design direction

Aim for a quiet reading surface where controls appear only when needed.

| Surface | Keep | Verify / refine |
| --- | --- | --- |
| Reading | Borderless assistant Markdown, compact user bubbles, distinct code surfaces, and [FileExtensionIcon](../../CoCo/Components/Icons/FileExtensionIcon.swift) in prepared runs. | Keep file metadata out of paragraph flow; ensure copy excludes decorative icons. |
| Progress | [TranscriptRowView+Reveal](../../CoCo/Views/Conversation/Transcript/Rows/RowView/TranscriptRowView+Reveal.swift) uses [MetalBlurMorphView](../../CoCo/Components/Metal/MetalBlurMorphView.swift); [ShimmerTextView](../../CoCo/Components/Effects/ShimmerTextView.swift) uses a Core Animation gradient mask. | Restrict morph to brief state transitions and shimmer to active work; cancel both on reuse/completion; render static labels under Reduce Motion. |
| Controls | [LiquidGlassSurface](../../CoCo/Components/Effects/LiquidGlassSurface.swift), [ComposerDroplet](../../CoCo/Views/Conversation/Composer/Popups/ComposerDroplet.swift), and [ComposerPanelHost](../../CoCo/Views/Conversation/Composer/Popups/ComposerPanelHost.swift) define the temporary control language. | Grow brief choices out of the composer, standard forms for Settings, and persistent inspectors for files/diffs. Provide opaque fallbacks under Reduce Transparency. |
| Hierarchy | Native split view, breadcrumb, sidebar status indicators, and bottom-aligned composer. | Keep the transcript central; place actionable waiting states above the composer; tuck diagnostics behind a disclosure; restore first responder after dismissal. |
| Accessibility | Keyboard row actions, prepared hit regions, semantic colors, and motion preferences. | Test both appearances, live setting changes, VoiceOver order, non-color status cues, focus rings, and streaming while reading history. [COCO-010](../issues/COCO-010-accessible-appearance.md) |

## Delivery sequence

1. **M1 · Qualify a route.** Establish deterministic fixtures ([COCO-001](../issues/COCO-001-test-targets.md)), run discovery ([COCO-002](../issues/COCO-002-provider-discovery.md)) and readiness ([COCO-003](../issues/COCO-003-session-readiness.md)) against the same profile, gate controlled execution on approval policy ([COCO-006](../issues/COCO-006-approval-policy.md)), and ship redacted diagnostics ([COCO-004](../issues/COCO-004-diagnostics.md)) plus project-scoped MCP management ([COCO-005](../issues/COCO-005-mcp-manager.md)).
2. **M2 · Reproducible first run.** Drive onboarding ([COCO-007](../issues/COCO-007-onboarding.md)) from shared probes, apply live model/reasoning options ([COCO-009](../issues/COCO-009-live-catalogue.md)), expose inheritance in Settings ([COCO-008](../issues/COCO-008-settings-scope.md)), and qualify Light Mode and accessibility ([COCO-010](../issues/COCO-010-accessible-appearance.md)).
3. **M3 · Protect user history.** Treat durable storage ([COCO-011](../issues/COCO-011-durable-history.md)) as a release gate for ongoing project use. Restore authorized folders before resume or Git inspection ([COCO-012](../issues/COCO-012-workspace-identity.md)). Ensure account switches never silently bleed previous state.
4. **M4 & M5 · Expand from stable foundations.** Deliver real attachments, file inspector, and transcript search before orchestration or preview workflows. Keep remote pairing, inbound MCP control, third-party registry auto-installation, and scheduled workflow engines outside this first local-only plan.

See the [issue database](../issues/README.md) for acceptance criteria and failure fixtures. Unit fixtures alone never substitute for signed-app launch checks, real provider auth, visual inspection, or responsiveness profiling.
