---
id: COCO-012
title: "Restore approved folders and isolate drafts by thread"
status: Backlog
priority: P1
milestone: M3
labels: [workspaces, storage, permissions]
estimate: 3
dependencies: [COCO-011]
---

# COCO-012 · Restore approved folders and isolate drafts by thread

[M3 · Persistence & Workspaces](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-011](COCO-011-durable-history.md).

## Problem

Folder URLs live in the sidebar. A missing working directory can fall back to home. One composer and one active reply task are reused during navigation.

## Goal

Restore only the selected workspace and keep a draft, queue and pending turn attached to their original thread.

## Design Notes

Use the folder importer and scoped access appropriate to the signed target. Replace temporary project keys from Settings with durable IDs. Project names alone cannot authorize a directory.

## Acceptance Criteria

- [ ] Persist authorized folder references. Resolve moved, inaccessible and stale references before session creation. Offer Locate or Cancel with no automatic fallback to another folder.
- [ ] Keep text, quotes, attachments, queue, selection and effective provider separate across threads. Late async results update only the original owner.
- [ ] Define switching during a turn. Keep it running under its owner or explicitly confirm stopping and issue cancellation. Preserve accurate waiting, stopped and failed states in the sidebar.
- [ ] Close scoped access when work ends. Revalidate remembered permissions and overrides after a folder is replaced.

## Files

- Inspect [SidebarProject.swift](../../CoCo/Models/Sidebar/SidebarProject.swift), [SidebarThread.swift](../../CoCo/Models/Sidebar/SidebarThread.swift), [SidebarViewModel.swift](../../CoCo/Views/Sidebar/SidebarViewModel.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [ComposerViewModel.swift](../../CoCo/Views/Conversation/Composer/ComposerViewModel.swift), [QueuedDraft.swift](../../CoCo/Models/Conversation/Composer/QueuedDraft.swift), [project.xcproj](../../CoCo.xcodeproj/project.xcproj).
- Proposed additions include `CoCo/Engine/Conversation/WorkspaceAccess.swift`.

## Verification

Use two folders with matching names. Move one between launches, revoke access, switch during a delayed attachment import and return after a queued message. Assert the exact cwd, content and ownership for every turn.
