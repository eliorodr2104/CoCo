---
id: COCO-015
title: "Preserve attachment bytes and send supported ACP images"
status: Backlog
priority: P1
milestone: M4
labels: [attachments, acp, privacy]
estimate: 5
dependencies: [COCO-003, COCO-011, COCO-012]
---

# COCO-015 · Preserve attachment bytes and send supported ACP images

[M4 · Transcript & Editor Polish](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-003](COCO-003-session-readiness.md), [COCO-011](COCO-011-durable-history.md), [COCO-012](COCO-012-workspace-identity.md).

## Problem

Import currently produces a generated filename and metadata. Prompt construction sends an attachment URI with no demonstrated resolver. Both native bridges reduce links to labels and omit image blocks.

## Goal

Make the payload match the attachment shown in the composer, including after a queue edit or restart.

## Design Notes

Use one import path for file picker, drop and paste. Validate content, size and image dimensions off MainActor. Keep thumbnail work in the existing pipeline. Separate durable blob identity from a human filename.

## Acceptance Criteria

- [ ] Stage readable bytes in app-controlled storage before acknowledging import. Reject unsupported, oversized, unreadable and corrupt data visibly. Enforce per-file and total encoded budgets.
- [ ] For image-capable ACP sessions emit ordered image blocks with base64 data and detected MIME type. Keep text and attachment order deterministic. Verify image-only prompts.
- [ ] Never send a fabricated link or silent filename substitute. Offer removal or an explicitly supported alternative when images or resources cannot be delivered. Keep the draft intact.
- [ ] Clean up unreferenced blobs on removal and failed imports. Retain bytes referenced by drafts or history. Keep payloads out of diagnostics.

## Files

- Inspect [AttachmentSource.swift](../../CoCo/Models/Conversation/Attachments/AttachmentSource.swift), [MessageAttachment.swift](../../CoCo/Models/Conversation/Attachments/MessageAttachment.swift), [ComposerPasteboard.swift](../../CoCo/Views/Conversation/Composer/Field/ComposerPasteboard.swift), [ComposerTextView+Attachments.swift](../../CoCo/Views/Conversation/Composer/Field/ComposerTextView+Attachments.swift), [AttachmentThumbnails.swift](../../CoCo/Views/Conversation/Transcript/Attachments/AttachmentThumbnails.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [ProviderContentBlock.swift](../../CoCo/Models/ACP/Session/ProviderContentBlock.swift), [ClaudeSessionClient.swift](../../CoCo/Engine/ACP/Clients/ClaudeSessionClient.swift), [CodexAppServerClient.swift](../../CoCo/Engine/ACP/Clients/CodexAppServerClient.swift).
- Proposed additions include `CoCo/Engine/Conversation/AttachmentStore.swift`.

## Verification

Import identical PNG bytes through all three routes. Decode captured JSON and compare bytes and MIME. Test malformed images, unsupported native bridges, duplicate names, cancellation, queue edits and restart. Profile a large import for main-thread stalls.
