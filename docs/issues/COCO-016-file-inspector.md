---
id: COCO-016
title: "Open transcript files in a native reader and editor drawer"
status: Backlog
priority: P2
milestone: M4
labels: [editor, transcript, permissions]
estimate: 5
dependencies: [COCO-012]
---

# COCO-016 · Open transcript files in a native reader and editor drawer

[M4 · Transcript & Editor Polish](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-012](COCO-012-workspace-identity.md).

## Problem

Row actions already invoke onOpenFile for file URLs when installed. The current composition wires attachment opening separately and ordinary file links fall through to the system workspace.

## Goal

Let users inspect referenced code alongside the conversation and edit only when authorized.

## Design Notes

Wire TranscriptController.onOpenFile from the composition root. Reuse the extension icon and an AppKit text view in a resizable trailing inspector. Keep Markdown borderless. Resolve and load files off MainActor.

## Acceptance Criteria

- [ ] Click, keyboard and VoiceOver open the same approved file and optional line. Keep web and mail links external. Preserve transcript selection, scroll and composer content on close.
- [ ] Check resolved path containment and scoped access before reading. Recheck before writing. Handle escaped symlinks, missing files, binaries and oversized files without displaying private contents.
- [ ] Default to read-only under current project settings. Enable editing only with verified write authorization. Support undo, explicit save, external-change conflicts and a dirty-close decision. Never overwrite a changed file silently.

## Files

- Inspect [TranscriptController.swift](../../CoCo/Views/Conversation/Transcript/TranscriptController.swift), [TranscriptController+Keyboard.swift](../../CoCo/Views/Conversation/Transcript/TranscriptController+Keyboard.swift), [RowAction.swift](../../CoCo/Views/Conversation/Transcript/Rows/RowAction.swift), [PreparedText.swift](../../CoCo/Views/Conversation/Transcript/Rows/PreparedText.swift), [FileExtensionIcon.swift](../../CoCo/Components/FileExtensionIcon.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [WorkspaceOpening.swift](../../CoCo/Core/System/WorkspaceOpening.swift), [project.xcproj](../../CoCo.xcodeproj/project.xcproj).
- Proposed additions include `CoCo/Views/Conversation/Inspector/FileInspector.swift`.

## Verification

Use temporary fixtures with a percent-encoded name, outside-root symlink, invalid UTF-8 and a concurrent edit. Exercise each input route, Escape, denied write, conflict and successful authorized save. Compare bytes and focus before and after.
