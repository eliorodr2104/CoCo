---
id: COCO-009
title: "Apply live model and reasoning options to the actual session"
status: Backlog
priority: P1
milestone: M2
labels: [providers, acp, composer]
estimate: 5
dependencies: [COCO-002, COCO-003]
---

# COCO-009 · Apply live model and reasoning options to the actual session

[M2 · Onboarding & Settings](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-002](COCO-002-provider-discovery.md), [COCO-003](COCO-003-session-readiness.md).

## Problem

The browser starts from static catalogues. The turn reads the provider alone and newSession returns just a string. A picker selection can imply a model or reasoning effort that was never requested.

## Goal

Make each visible selection traceable to a supported option and its acknowledged effective value.

## Design Notes

Keep the existing provider rail, search and effort navigation. Use opaque provider IDs alongside presentation labels. Scope cached choices to a profile and connection generation. Fetch outside the view.

## Acceptance Criteria

- [ ] Use session/options only when advertised. Otherwise consume supported setup results and updates, or show Provider default. Do not invent model IDs, effort levels or context limits.
- [ ] Pass supported choices during setup or through the documented update path and reconcile the response before sending. Surface rejection without silently swapping models.
- [ ] Capture selection when queueing a draft. Invalidate stale catalogue results on profile changes and show the active choice separately from the next choice.
- [ ] Hide unsupported controls on native bridges until a documented mapping is tested. Include keyboard-accessible loading, empty and retry states.

## Files

- Inspect [ComposerViewModel.swift](../../CoCo/Views/Conversation/Composer/ComposerViewModel.swift), [ComposerModelBrowser.swift](../../CoCo/Views/Conversation/Composer/ModelPicker/ComposerModelBrowser.swift), [ModelInfo.swift](../../CoCo/Models/Conversation/Models/ModelInfo.swift), [ModelSelection.swift](../../CoCo/Models/Conversation/Models/ModelSelection.swift), [ReasoningEffort.swift](../../CoCo/Models/Conversation/Models/ReasoningEffort.swift), [ProviderClientProtocol.swift](../../CoCo/Core/ACP/ProviderClientProtocol.swift), [ACPClient.swift](../../CoCo/Engine/ACP/Clients/ACPClient.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [QueuedDraft.swift](../../CoCo/Models/Conversation/Composer/QueuedDraft.swift).
- Proposed additions include `CoCo/Models/ACP/Session/ProviderSessionOptions.swift`.

## Verification

Replay two profiles with the same model label and different IDs, an unknown effort, delayed updates and an option removed during a queued turn. Assert outgoing request values and resulting picker state.
