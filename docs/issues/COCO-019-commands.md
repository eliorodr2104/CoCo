---
id: COCO-019
title: "Route a command palette and app-wide keyboard shortcuts"
status: Backlog
priority: P2
milestone: M5
labels: [keyboard, search, accessibility]
estimate: 3
dependencies: [COCO-008, COCO-017]
---

# COCO-019 · Route a command palette and app-wide keyboard shortcuts

[M5 · Orchestration & Power Features](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-008](COCO-008-settings-scope.md), [COCO-017](COCO-017-transcript-find.md).

## Problem

The model browser, composer and transcript each handle keys. There is no shared application command surface for switching threads or finding actions.

## Goal

Make high-frequency actions discoverable from menus and one keyboard palette in the active window.

## Design Notes

Use SwiftUI Commands and focused values. Add Command-K for a restrained glass panel. Keep shortcuts application-wide while CoCo is active. Avoid system-wide event capture.

## Acceptance Criteria

- [ ] Expose new thread, open project, provider setup, Settings, Find and thread switching. Menus and palette share validation and disabled reasons.
- [ ] Search titles and projects first. Group message matches from the history query and jump by stable ID. A command-only filter never runs a highlighted action without confirmation by click or Return.
- [ ] Arrow keys and VoiceOver move predictably. Escape dismisses the foremost popup and restores the previous responder. Respect IME, text editing, local Find, modal sheets and existing Send shortcuts.

## Files

- Inspect [MyApp.swift](../../CoCo/MyApp.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [SidebarViewModel.swift](../../CoCo/Views/Sidebar/SidebarViewModel.swift), [ComposerTextView.swift](../../CoCo/Views/Conversation/Composer/Field/ComposerTextView.swift), [ComposerModelBrowser.swift](../../CoCo/Views/Conversation/Composer/ModelPicker/ComposerModelBrowser.swift), [TranscriptController+Keyboard.swift](../../CoCo/Views/Conversation/Transcript/Controller/TranscriptController+Keyboard.swift).
- Proposed additions include `CoCo/Views/Shell/CommandPalette.swift`.

## Verification

Use two windows, an open model menu, a file inspector and a composing text field. Verify every shortcut routes once to the correct owner and disabled actions never run. Check keyboard-only return to a search hit.
