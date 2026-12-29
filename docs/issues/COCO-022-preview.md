---
id: COCO-022
title: "Offer an opt-in project preview with explicit sharing"
status: Backlog
priority: P3
milestone: M5
labels: [preview, privacy, editor]
estimate: 5
dependencies: [COCO-006, COCO-016]
---

# COCO-022 · Offer an opt-in project preview with explicit sharing

[M5 · Orchestration & Power Features](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-006](COCO-006-approval-policy.md), [COCO-016](COCO-016-file-inspector.md).

## Problem

Web links currently open through the system workspace. There is no isolated preview tab, page-to-composer selection or browser authority model.

## Goal

Let the user inspect an explicitly chosen development page beside chat and deliberately attach a selection.

## Design Notes

Reuse the inspector with a macOS-guarded WKWebView and separate ephemeral website data. Keep external opening the default. Start with user-operated preview only. Agent automation requires its own permission and verification work.

## Acceptance Criteria

- [ ] Open only on explicit user action. Show the origin, loading, retry, back and close. Reject unexpected schemes, unapproved redirects, file access and new windows. Never discover local ports automatically.
- [ ] Start without shared browser cookies, automatic downloads, microphone, camera or agent control. Closing the preview invalidates pending requests and releases ephemeral state.
- [ ] Preview selected text or a cropped capture before adding it through the ordinary draft flow. Allow removal. Never send page data automatically. Preserve native Find and keyboard focus.

## Files

- Inspect [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [TranscriptController+Keyboard.swift](../../CoCo/Views/Conversation/Transcript/Controller/TranscriptController+Keyboard.swift), [RowAction.swift](../../CoCo/Views/Conversation/Transcript/Rows/Parts/RowAction.swift), [WorkspaceOpening.swift](../../CoCo/Core/System/WorkspaceOpening.swift), [ComposerViewModel.swift](../../CoCo/Views/Conversation/Composer/ComposerViewModel.swift), [AttachmentSource.swift](../../CoCo/Models/Conversation/Attachments/AttachmentSource.swift).
- Proposed additions include `CoCo/Views/Conversation/Inspector/WebPreview.swift`.

## Verification

Use an isolated test page with a cross-origin redirect, popup, blocked permission request and synthetic private field. Assert zero agent events before confirmation, no retained login state after close and no unexpected navigation.
