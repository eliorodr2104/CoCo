---
id: COCO-020
title: "Compact or start a fresh provider context explicitly"
status: Backlog
priority: P2
milestone: M5
labels: [acp, transcript, providers]
estimate: 3
dependencies: [COCO-013]
---

# COCO-020 · Compact or start a fresh provider context explicitly

[M5 · Orchestration & Power Features](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-013](COCO-013-session-continuity.md).

## Problem

Projection already renders manual compaction, automatic compaction and fresh-start separators. The client contract has no corresponding user action or confirmed transition path.

## Goal

Let users reduce context or start empty while retaining the readable local conversation.

## Design Notes

Expose actions in the thread menu with an explanation of what the agent will retain. Use only a documented provider capability or command. Separate reported usage from estimates and unknown values.

## Acceptance Criteria

- [ ] Enable Compact only when supported and idle. Commit one contextCompacted event after provider confirmation. Deduplicate automatic notifications and preserve their distinct event kind.
- [ ] Fresh Start confirms the scope, establishes a new binding without previous history and writes contextFreshStart once. Keep old messages searchable and unchanged.
- [ ] Handle a pending permission, queued prompt, cancellation, reconnect and failed replacement without losing the previous binding or reporting false success. Explicitly confirm which context receives queued work.

## Files

- Inspect [ConversationEvent.swift](../../CoCo/Models/Conversation/Transcript/ConversationEvent.swift), [ConversationProjection.swift](../../CoCo/Views/Conversation/Transcript/Source/ConversationProjection.swift), [TranscriptItem.swift](../../CoCo/Views/Conversation/Transcript/Source/TranscriptItem.swift), [TranscriptWording.swift](../../CoCo/Views/Conversation/Transcript/Style/TranscriptWording.swift), [ProviderClientProtocol.swift](../../CoCo/Core/ACP/ProviderClientProtocol.swift), [ProviderTurnAdapter.swift](../../CoCo/Engine/ACP/Turns/ProviderTurnAdapter.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift).

## Verification

Replay success, unsupported operation, duplicate notifications, failed creation and cancellation. Reopen after each case, compare separator order and inspect the next prompt for unintended history.
