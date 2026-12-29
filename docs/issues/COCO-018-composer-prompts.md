---
id: COCO-018
title: "Insert reusable prompts and discover provider skills"
status: Backlog
priority: P2
milestone: M4
labels: [composer, providers]
estimate: 3
dependencies: [COCO-009, COCO-012]
---

# COCO-018 · Insert reusable prompts and discover provider skills

[M4 · Transcript & Editor Polish](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-009](COCO-009-live-catalogue.md), [COCO-012](COCO-012-workspace-identity.md).

## Problem

The composer already edits drafts, quotes, queued messages and attachments. It lacks reusable templates and a way to distinguish a provider command from ordinary text.

## Goal

Insert a user-owned template or discover a command without disrupting native editing or accidentally executing it.

## Design Notes

Use the existing popup presenter with compact grouped rows. Keep local templates and provider-advertised skills distinct. Offer project and personal scopes. Only present commands supplied by the active session.

## Acceptance Criteria

- [ ] Create, edit, rename and remove templates. Insert at the selection as one undoable edit with a visible preview. No automatic send, shell substitution or implicit file reads.
- [ ] Handle slash and skill suggestions outside marked text and code spans. Ignore stale catalogues. Show unsupported and empty states without blocking literal text.
- [ ] Arrow keys, Return and Escape work with VoiceOver. Preserve queue order, attachments, quote and model when applying a template or editing a queued draft.

## Files

- Inspect [ComposerViewModel.swift](../../CoCo/Views/Conversation/Composer/ComposerViewModel.swift), [ComposerTextView.swift](../../CoCo/Views/Conversation/Composer/Field/ComposerTextView.swift), [ComposerField.swift](../../CoCo/Views/Conversation/Composer/Field/ComposerField.swift), [ComposerPanelHost.swift](../../CoCo/Views/Conversation/Composer/Popups/ComposerPanelHost.swift), [ComposerDroplet.swift](../../CoCo/Views/Conversation/Composer/Popups/ComposerDroplet.swift), [OutgoingStrip.swift](../../CoCo/Views/Conversation/Composer/Strips/Outgoing/OutgoingStrip.swift), [QueuedDraft.swift](../../CoCo/Models/Conversation/Composer/QueuedDraft.swift), [ProviderSessionUpdate.swift](../../CoCo/Models/ACP/Session/ProviderSessionUpdate.swift).
- Proposed additions include `CoCo/Models/Conversation/PromptTemplate.swift`, `CoCo/Views/Conversation/Composer/Popups/PromptMenu.swift`.

## Verification

Test IME composition, pasted Markdown, name collisions, stale results after switching, undo and a template containing shell-like text. Verify exact sent text with a fake provider and zero sends on selection.
