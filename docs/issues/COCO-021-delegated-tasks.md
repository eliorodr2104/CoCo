---
id: COCO-021
title: "Show delegated work and route child approvals safely"
status: Backlog
priority: P2
milestone: M5
labels: [orchestration, permissions, workspaces]
estimate: 5
dependencies: [COCO-006, COCO-013, COCO-014]
---

# COCO-021 · Show delegated work and route child approvals safely

[M5 · Orchestration & Power Features](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-006](COCO-006-approval-policy.md), [COCO-013](COCO-013-session-continuity.md), [COCO-014](COCO-014-worktrees-diffs.md).

## Problem

A single conversation view model owns the active reply. Tool summaries are not a durable parent-child relationship. Concurrent children could compete for one permission banner or finish a parent incorrectly.

## Goal

Distinguish read-only provider activity from independently controllable CoCo child sessions.

## Design Notes

Use a disclosure under the parent with compact status, provider and checkout labels. Create a child only on explicit delegation. Persist identity, parent, run, capability, permission ceiling and result reference.

## Acceptance Criteria

- [ ] Show native children only from structured provider events. Keep them read-only unless control is documented. For managed children, preview the task, target, context and shared or isolated checkout before launch.
- [ ] Enforce a bounded concurrency limit and parent permission ceiling. Label each approval with its child and route exactly once even while another thread is selected.
- [ ] Track queued, running, waiting, cancelled, failed and completed children independently. Stop a child without stopping siblings. Show unresolved work on parent completion and reconcile interrupted runs after restart without rerunning them.
- [ ] Make shared-checkout conflicts visible. Do not silently duplicate the full transcript, share secrets or remove a dirty worktree.

## Files

- Inspect [SidebarThread.swift](../../CoCo/Models/Sidebar/SidebarThread.swift), [SidebarThreadStatus.swift](../../CoCo/Models/Sidebar/SidebarThreadStatus.swift), [SidebarThreadRow.swift](../../CoCo/Views/Sidebar/SidebarThreadRow.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [ProviderPermissionBridge.swift](../../CoCo/Engine/ACP/Turns/ProviderPermissionBridge.swift), [ProviderTurnAdapter.swift](../../CoCo/Engine/ACP/Turns/ProviderTurnAdapter.swift), [ConversationProjection.swift](../../CoCo/Views/Conversation/Transcript/Source/ConversationProjection.swift).
- Proposed additions include `CoCo/Models/Conversation/DelegatedTask.swift`, `CoCo/Engine/Conversation/TaskCoordinator.swift`.

## Verification

Run two scripted children with identical provider request IDs. Deny one, cancel the other, replay a late result and restart mid-wait. Verify ownership, no duplicate execution, accurate parent state and keyboard access.
