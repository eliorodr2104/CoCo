---
id: COCO-006
title: "Scope permission replies and remember explicit rules"
status: Backlog
priority: P0
milestone: M1
labels: [permissions, acp, privacy]
estimate: 5
dependencies: [COCO-002, COCO-003]
---

# COCO-006 · Scope permission replies and remember explicit rules

[M1 · Live ACP & MCP Setup](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-002](COCO-002-provider-discovery.md), [COCO-003](COCO-003-session-readiness.md).

## Problem

The bridge cancels a superseded request. The banner exposes agent choices, including persistent kinds, but CoCo has no local rule ledger. Both native permission response methods are empty.

## Goal

Prevent approvals from crossing projects, sessions or requests and tell users who enforces each mode.

## Design Notes

Default to asking on controllable routes. Display provider-managed behavior on native routes. Separate a provider’s own persistent choice from an explicitly saved CoCo rule and explain the limits of local revocation.

## Acceptance Criteria

- [ ] Bind every prompt to profile, connection generation, session, thread and request ID. Queue concurrent requests, identify the originating tool and cancel outstanding replies exactly once on stop or disconnect.
- [ ] Send the current optionId for allow_once, reject_once, allow_always or reject_always only when offered. Never replay a previous option ID. Unknown, incomplete or changed actions require a new decision or cancellation.
- [ ] Persist explicit allow and deny rules only for a stable, fully scoped action including target and project. Deny wins conflicts. Show matching scope and revocation in Settings. Expire grants when executable or project identity changes.
- [ ] Show effective mode in the composer. Hide or disable modes the bridge cannot enforce. Never convert missing approval support into automatic approval.

## Files

- Inspect [ProviderPermissionHandling.swift](../../CoCo/Core/ACP/ProviderPermissionHandling.swift), [ProviderPermissionBridge.swift](../../CoCo/Engine/ACP/Turns/ProviderPermissionBridge.swift), [ProviderPermissionOption.swift](../../CoCo/Models/ACP/Permissions/ProviderPermissionOption.swift), [ProviderPermissionRequest.swift](../../CoCo/Models/ACP/Permissions/ProviderPermissionRequest.swift), [AgentInteractionBubbleView.swift](../../CoCo/Views/Conversation/Transcript/Rows/Interaction/AgentInteractionBubbleView.swift), [ACPClient.swift](../../CoCo/Engine/ACP/Clients/ACPClient.swift), [ClaudeSessionClient.swift](../../CoCo/Engine/ACP/Clients/ClaudeSessionClient.swift), [CodexAppServerClient.swift](../../CoCo/Engine/ACP/Clients/CodexAppServerClient.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift).
- Proposed additions include `CoCo/Engine/ACP/Turns/ProviderPermissionPolicy.swift`.

## Verification

Interleave equal request IDs from two clients, switch threads with a pending prompt, revoke and restart. Replay changed paths, symlink escapes, changed flags and missing option kinds. Verify no decision leaks and every continuation finishes once.
