---
id: COCO-011
title: "Persist projects, threads, messages, events and session bindings"
status: Backlog
priority: P0
milestone: M3
labels: [storage, workspaces]
estimate: 5
dependencies: [COCO-001]
---

# COCO-011 · Persist projects, threads, messages, events and session bindings

[M3 · Persistence & Workspaces](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-001](COCO-001-test-targets.md).

## Problem

The shell creates an in-memory actor and seed data. Projects and provider bindings live elsewhere in memory. Relaunch loses the conversation and the write protocol cannot signal disk failure.

## Goal

Restore the same timeline and project hierarchy after relaunch without reading an entire thread into the UI.

## Design Notes

Prefer an actor-owned SQLite store with indexed bounded reads. SwiftData is acceptable if it passes the same ordering and recovery tests. Preserve the composed ConversationStore interface and add typed write failures through its callers. Keep the in-memory actor for fixtures.

## Acceptance Criteria

- [ ] Persist stable IDs, project and thread metadata, ordered messages, delivery, quotes, attachment references, event timestamps and localOrder, and provider-scoped remote session metadata. Keep credentials and raw transport frames out.
- [ ] Commit related changes transactionally. Publish success only after commit. On disk failure preserve recoverable drafts and surface the error. Never reset a damaged database silently.
- [ ] Restore the last valid selection, empty state and partial replies. Mark interrupted work explicitly without automatically reissuing prompts. Disable production seeding.
- [ ] Version the schema and test migration. Index bounded timeline reads and ensure equal timestamps and page boundaries preserve ordering and identity.

## Files

- Inspect [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [ConversationWriting.swift](../../CoCo/Core/Conversation/ConversationWriting.swift), [ConversationWindowSource.swift](../../CoCo/Views/Conversation/Transcript/Source/ConversationWindowSource.swift), [InMemoryConversationSource.swift](../../CoCo/Engine/Conversation/InMemoryConversationSource.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [ProviderTurnAdapter.swift](../../CoCo/Engine/ACP/Turns/ProviderTurnAdapter.swift), [ConversationProjection.swift](../../CoCo/Views/Conversation/Transcript/Source/ConversationProjection.swift), [SidebarViewModel.swift](../../CoCo/Views/Sidebar/SidebarViewModel.swift), [MessageSnapshot.swift](../../CoCo/Models/Conversation/Transcript/MessageSnapshot.swift), [ConversationEvent.swift](../../CoCo/Models/Conversation/Transcript/ConversationEvent.swift).
- Proposed additions include `CoCo/Engine/Conversation/SQLiteConversationStore.swift`.

## Verification

Run the same projection fixtures against memory and a temporary on-disk database. Reopen after a partial turn, inject a failed transaction, migrate a previous fixture and compare IDs, ordering and counts across page edges. Remove the test database and sidecars.
