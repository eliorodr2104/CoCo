---
id: COCO-013
title: "Resume, fork and switch provider without losing history"
status: Backlog
priority: P1
milestone: M3
labels: [providers, acp, storage]
estimate: 5
dependencies: [COCO-003, COCO-009, COCO-012]
---

# COCO-013 · Resume, fork and switch provider without losing history

[M3 · Persistence & Workspaces](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-003](COCO-003-session-readiness.md), [COCO-009](COCO-009-live-catalogue.md), [COCO-012](COCO-012-workspace-identity.md).

## Problem

ConversationViewModel remembers one provider and session pair per conversation. Native adapters retain remote IDs internally. There is no durable load path and an adapter lookup uses the session string alone.

## Goal

Keep the local thread authoritative while showing exactly what context a provider can recover.

## Design Notes

Distinguish local thread, profile, provider session, connection generation and turn. Offer native resume, replaying load and independent fork only where supported. Show a preview before any cross-provider transfer.

## Acceptance Criteria

- [ ] Restore the actual remote ID with matching profile and workspace. Prefer supported resume or load. Deduplicate replayed messages and events. A stale ID leaves local history readable.
- [ ] A fork records its parent and cutoff. Further edits and prompts cannot alter the parent. Unsupported native fork offers an explicitly labeled local copy with a new session.
- [ ] For a switch, show the target and a bounded, editable handoff. Exclude attachments and sensitive tool output by default. Allow starting empty or cancelling.
- [ ] Route updates by full identity. Switching back cannot attach the wrong provider, apply stale completion or imply knowledge of intervening messages.

## Files

- Inspect [ProviderClientProtocol.swift](../../CoCo/Core/ACP/ProviderClientProtocol.swift), [ProviderCapabilities.swift](../../CoCo/Models/ACP/Provider/ProviderCapabilities.swift), [ACPClient.swift](../../CoCo/Engine/ACP/Clients/ACPClient.swift), [ClaudeSessionClient.swift](../../CoCo/Engine/ACP/Clients/ClaudeSessionClient.swift), [CodexAppServerClient.swift](../../CoCo/Engine/ACP/Clients/CodexAppServerClient.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [SidebarThread.swift](../../CoCo/Models/Sidebar/SidebarThread.swift), [ProviderTurnAdapter.swift](../../CoCo/Engine/ACP/Turns/ProviderTurnAdapter.swift).
- Proposed additions include `CoCo/Models/Conversation/SessionBinding.swift`.

## Verification

Replay load twice, a missing session, identical IDs on two providers and A → B → A with delayed chunks. Relaunch between turns. Compare handoff bytes, message counts, parent history and active model.
