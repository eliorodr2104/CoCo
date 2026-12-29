---
id: COCO-008
title: "Make inherited settings and active overrides visible"
status: Backlog
priority: P2
milestone: M2
labels: [settings, workspaces]
estimate: 3
dependencies: [COCO-002, COCO-005, COCO-006]
---

# COCO-008 · Make inherited settings and active overrides visible

[M2 · Onboarding & Settings](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-002](COCO-002-provider-discovery.md), [COCO-005](COCO-005-mcp-manager.md), [COCO-006](COCO-006-approval-policy.md).

## Problem

ConversationPreferences holds typography, time, tool and Send behavior, while provider and tool choices live separately. A user needs to know whether a change affects this Mac, this project or just a future turn.

## Goal

Unify existing panes under native Settings and show the effective value at the point of use.

## Design Notes

Keep appearance and keyboard behavior device-wide. Let project defaults narrow provider, tool and approval choices. Reuse the resolver from the Tools pane. Persist only validated values through an injected preferences store.

## Acceptance Criteria

- [ ] Open with Command-comma and retain the selected pane. Display the scope and inherited value for each overridable field. Reset removes the override without copying defaults.
- [ ] Apply font, size, timestamps, tool disclosure and Send preference to existing views. Preserve scroll position and unsent text when layout changes.
- [ ] Show when a change requires a new session. Project changes cannot widen a restricted mode silently. Malformed stored values fall back to safe defaults with a repair action.

## Files

- Inspect [MyApp.swift](../../CoCo/MyApp.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [ConversationPreferences.swift](../../CoCo/Models/Conversation/Session/ConversationPreferences.swift), [SidebarProject.swift](../../CoCo/Models/Sidebar/SidebarProject.swift), [TranscriptHost.swift](../../CoCo/Views/Conversation/Transcript/Host/TranscriptHost.swift), [ConversationComposer.swift](../../CoCo/Views/Conversation/Composer/ConversationComposer.swift).
- Proposed additions include `CoCo/Views/Settings/SettingsView.swift`.

## Verification

Switch between two projects and windows, reset one override and relaunch. Check rendered text, Send behavior and the unchanged project. Test invalid values using a disposable suite removed at teardown.
