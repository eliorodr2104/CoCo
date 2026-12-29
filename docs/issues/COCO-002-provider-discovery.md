---
id: COCO-002
title: "Discover local agents and edit launch profiles in Settings"
status: Backlog
priority: P1
milestone: M1
labels: [providers, settings]
estimate: 3
dependencies: [COCO-001]
---

# COCO-002 · Discover local agents and edit launch profiles in Settings

[M1 · Live ACP & MCP Setup](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-001](COCO-001-test-targets.md).

## Problem

The picker offers eight provider families. Four have default launch profiles. The registry can replace a profile, but there is no user-facing way to correct a missing executable or see which bridge will run.

## Goal

Make a saved launch profile inspectable and correctable before sending a prompt.

## Design Notes

Add a macOS Settings scene with Providers as its first pane. Share registry ownership across windows through the app root. Use the existing resolver off MainActor and separate discovery from execution.

## Acceptance Criteria

- [ ] Show the resolved executable, bridge kind, literal argv rows and missing or inaccessible states. Allow a file picker, manual override and reset. Never run shell interpolation or an installer during discovery.
- [ ] Save validated profile metadata under a stable profile ID. Store only references for protected values. Reject an invalid edit without replacing a working client.
- [ ] Mark unsupported picker entries unavailable with a setup action. A discovered native CLI still has unverified login status.
- [ ] Defer replacement during active work or explicitly stop it. Invalidate affected listeners and session bindings before using a changed profile.

## Files

- Inspect [MyApp.swift](../../CoCo/MyApp.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [ProviderProfile.swift](../../CoCo/Models/ACP/Provider/ProviderProfile.swift), [ProviderRegistry.swift](../../CoCo/Engine/ACP/Registry/ProviderRegistry.swift), [StdioACPTransport.swift](../../CoCo/Engine/ACP/Transport/StdioACPTransport.swift), [ModelProvider.swift](../../CoCo/Models/Conversation/Models/ModelProvider.swift).
- Proposed additions include `CoCo/Views/Settings/Providers/ProviderSettingsView.swift`.

## Verification

Inject a fake search path with a duplicate name, spaces, non-executable file and missing binary. Relaunch with an isolated settings store. Confirm a second window observes the edit and unrelated profiles stay connected.
