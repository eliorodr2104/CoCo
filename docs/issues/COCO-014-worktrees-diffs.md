---
id: COCO-014
title: "Inspect Git changes and select an isolated worktree"
status: Backlog
priority: P2
milestone: M3
labels: [git, workspaces]
estimate: 5
dependencies: [COCO-012]
---

# COCO-014 · Inspect Git changes and select an isolated worktree

[M3 · Persistence & Workspaces](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-012](COCO-012-workspace-identity.md).

## Problem

The sidebar associates a folder with a project and tool updates can mention paths. Neither identifies a checkout, comparison base or which files the user already changed.

## Goal

Make the checkout and comparison source explicit before a user delegates work or reviews edits.

## Design Notes

Show branch and worktree in the breadcrumb with a trailing inspector. Keep Git I/O and diff parsing off MainActor. Start read-only under current file access settings. Require an authorized writable destination before creation.

## Acceptance Criteria

- [ ] Detect plain folders and Git worktrees. Hide Git actions on plain folders. Select an existing checkout and bind the actual directory to the thread.
- [ ] Preview base revision, destination and branch before creating a worktree. Disable creation without write access. Block a shared checkout switch during active work. Never clean or discard user edits.
- [ ] Show working tree, staged and base comparisons with file counts, renames, untracked and binary states. Label truncated output. Do not attribute unrelated changes to a turn.
- [ ] Cancel stale reads when switching threads. Handle detached HEAD, missing base, conflicts and removed worktrees without silently changing cwd.

## Files

- Inspect [SidebarProject.swift](../../CoCo/Models/Sidebar/SidebarProject.swift), [SidebarThread.swift](../../CoCo/Models/Sidebar/SidebarThread.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [ProviderToolCallUpdate.swift](../../CoCo/Models/ACP/Session/ProviderToolCallUpdate.swift), [WorkspaceOpening.swift](../../CoCo/Core/System/WorkspaceOpening.swift), [project.xcproj](../../CoCo.xcodeproj/project.xcproj).
- Proposed additions include `CoCo/Engine/Git/GitWorkspace.swift`, `CoCo/Views/Conversation/Inspector/DiffInspector.swift`.

## Verification

Use a disposable repository with dirty, staged, renamed, binary and Unicode paths. Compare results with Git output. Verify the original checkout remains byte-identical across selection, cancellation and a denied create.
