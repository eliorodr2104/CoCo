---
id: COCO-007
title: "Guide first launch from discovery to a verified reply"
status: Backlog
priority: P1
milestone: M2
labels: [onboarding, providers]
estimate: 3
dependencies: [COCO-002, COCO-003, COCO-004, COCO-006]
---

# COCO-007 · Guide first launch from discovery to a verified reply

[M2 · Onboarding & Settings](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-002](COCO-002-provider-discovery.md), [COCO-003](COCO-003-session-readiness.md), [COCO-004](COCO-004-diagnostics.md), [COCO-006](COCO-006-approval-policy.md).

## Problem

The shell boots with sample projects and a sample conversation. A user can reach Send before they know which agent, folder and account will be used.

## Goal

Make one verified provider and one deliberately selected workspace sufficient to begin.

## Design Notes

Use a short native sheet with a persistent Back action. Share provider rows, probes and recovery actions with Settings. Keep the empty transcript visible behind it. Treat demo content as an explicit preview.

## Acceptance Criteria

- [ ] Detect installed CLIs without executing them. Show missing, located, login required, access denied and verified states as text. Offer manual path selection and a provider-specific setup link.
- [ ] Show a reviewed login command with Copy and a recheck action when supported. Never collect credentials or execute a command copied from agent output.
- [ ] Select a folder, identify the bridge, explain what will leave the Mac and offer a cancellable check. Require an ACP handshake for ACP routes. Mark actual prompt success separately from native binary discovery.
- [ ] Allow skip, resume and reopen from Settings. Preserve progress after failure. An empty install cannot send into a sample folder or silently use home.

## Files

- Inspect [MyApp.swift](../../CoCo/MyApp.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [ProviderProfile.swift](../../CoCo/Models/ACP/Provider/ProviderProfile.swift), [ProviderConnectionState.swift](../../CoCo/Models/ACP/Provider/ProviderConnectionState.swift), [SidebarViewModel.swift](../../CoCo/Views/Sidebar/SidebarViewModel.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift).
- Proposed additions include `CoCo/Views/Onboarding/Flow/OnboardingView.swift`.

## Verification

Drive fresh, offline, missing CLI, expired sign-in, rejected folder and successful setup with injected probes. Relaunch mid-flow and verify keyboard navigation, cancellation and no duplicate thread after the first real prompt.
