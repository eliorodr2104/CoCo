---
id: COCO-017
title: "Search full conversation history and jump to a match"
status: Backlog
priority: P2
milestone: M4
labels: [search, transcript, storage]
estimate: 3
dependencies: [COCO-011]
---

# COCO-017 · Search full conversation history and jump to a match

[M4 · Transcript & Editor Polish](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-011](COCO-011-durable-history.md).

## Problem

Sidebar filtering covers project names and thread titles. The transcript loads bounded windows and can reveal a message by ID, but there is no query path over older message bodies.

## Goal

Find text outside the rendered window without loading or laying out the entire transcript.

## Design Notes

Keep Command-F local to the focused surface. Return stable IDs and match ranges from an off-main search. Reuse reveal(message:) and the existing anchor logic. Highlight without rewriting Markdown.

## Acceptance Criteria

- [ ] Search the whole current thread in deterministic order. Handle Unicode, repeated matches, multiline code, empty results and deleted messages.
- [ ] Return and Shift-Return step through matches. Show count, announce position and reveal an off-window hit. Restore focus and the prior reading position on dismissal.
- [ ] Cancel stale queries and discard late results from other threads. New streamed text cannot force a reader back to the tail or clear selection.

## Files

- Inspect [SidebarViewModel.swift](../../CoCo/Views/Sidebar/SidebarViewModel.swift), [TranscriptController+Operations.swift](../../CoCo/Views/Conversation/Transcript/Controller/TranscriptController+Operations.swift), [TranscriptWindow.swift](../../CoCo/Views/Conversation/Transcript/Source/TranscriptWindow.swift), [ConversationWindowSource.swift](../../CoCo/Views/Conversation/Transcript/Source/ConversationWindowSource.swift), [ScrollAnchor.swift](../../CoCo/Views/Conversation/Transcript/Layout/ScrollAnchor.swift), [TranscriptSelection.swift](../../CoCo/Views/Conversation/Transcript/TranscriptSelection.swift).
- Proposed additions include `CoCo/Views/Conversation/Transcript/TranscriptFindBar.swift`.

## Verification

Seed several windows with identical phrases, emoji and composed characters. Jump both directions during streaming and resize. Measure query and main-thread layout time separately and check the number of loaded rows stays bounded.
