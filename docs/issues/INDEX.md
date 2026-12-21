# CoCo issue index

[Conventions](README.md) · [Template](TEMPLATE.md) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

These 22 proposals describe future work. Start with the offline test targets, then verify the signed app before offering a live route. Dependencies and acceptance checks live in each issue.

## M1 · Live ACP & MCP Setup

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-001](COCO-001-test-targets.md) | Add deterministic ACP, projection and transcript geometry tests | Todo | P0 | testing, acp, transcript | 5 |
| [COCO-002](COCO-002-provider-discovery.md) | Discover local agents and edit launch profiles in Settings | Backlog | P1 | providers, settings | 3 |
| [COCO-003](COCO-003-session-readiness.md) | Verify session readiness and rebuild closed transports | Backlog | P0 | acp, providers, reliability | 5 |
| [COCO-004](COCO-004-diagnostics.md) | Explain failures and offer a redacted connection inspector | Backlog | P1 | acp, privacy, reliability | 3 |
| [COCO-005](COCO-005-mcp-manager.md) | Manage effective MCP servers by project and bridge | Backlog | P1 | mcp, settings, privacy | 5 |
| [COCO-006](COCO-006-approval-policy.md) | Scope permission replies and remember explicit rules | Backlog | P0 | permissions, acp, privacy | 5 |

## M2 · Onboarding & Settings

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-007](COCO-007-onboarding.md) | Guide first launch from discovery to a verified reply | Backlog | P1 | onboarding, providers | 3 |
| [COCO-008](COCO-008-settings-scope.md) | Make inherited settings and active overrides visible | Backlog | P2 | settings, workspaces | 3 |
| [COCO-009](COCO-009-live-catalogue.md) | Apply live model and reasoning options to the actual session | Backlog | P1 | providers, acp, composer | 5 |
| [COCO-010](COCO-010-accessible-appearance.md) | Qualify Light Mode and accessible interaction states | Backlog | P1 | accessibility, design, transcript | 3 |

## M3 · Persistence & Workspaces

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-011](COCO-011-durable-history.md) | Persist projects, threads, messages, events and session bindings | Backlog | P0 | storage, workspaces | 5 |
| [COCO-012](COCO-012-workspace-identity.md) | Restore approved folders and isolate drafts by thread | Backlog | P1 | workspaces, storage, permissions | 3 |
| [COCO-013](COCO-013-session-continuity.md) | Resume, fork and switch provider without losing history | Backlog | P1 | providers, acp, storage | 5 |
| [COCO-014](COCO-014-worktrees-diffs.md) | Inspect Git changes and select an isolated worktree | Backlog | P2 | git, workspaces | 5 |

## M4 · Transcript & Editor Polish

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-015](COCO-015-image-prompts.md) | Preserve attachment bytes and send supported ACP images | Backlog | P1 | attachments, acp, privacy | 5 |
| [COCO-016](COCO-016-file-inspector.md) | Open transcript files in a native reader and editor drawer | Backlog | P2 | editor, transcript, permissions | 5 |
| [COCO-017](COCO-017-transcript-find.md) | Search full conversation history and jump to a match | Backlog | P2 | search, transcript, storage | 3 |
| [COCO-018](COCO-018-composer-prompts.md) | Insert reusable prompts and discover provider skills | Backlog | P2 | composer, providers | 3 |

## M5 · Orchestration & Power Features

| Issue | Outcome | Status | Priority | Labels | Points |
| --- | --- | --- | --- | --- | ---: |
| [COCO-019](COCO-019-commands.md) | Route a command palette and app-wide keyboard shortcuts | Backlog | P2 | keyboard, search, accessibility | 3 |
| [COCO-020](COCO-020-context-actions.md) | Compact or start a fresh provider context explicitly | Backlog | P2 | acp, transcript, providers | 3 |
| [COCO-021](COCO-021-delegated-tasks.md) | Show delegated work and route child approvals safely | Backlog | P2 | orchestration, permissions, workspaces | 5 |
| [COCO-022](COCO-022-preview.md) | Offer an opt-in project preview with explicit sharing | Backlog | P3 | preview, privacy, editor | 5 |
