---
id: COCO-004
title: "Explain failures and offer a redacted connection inspector"
status: Backlog
priority: P1
milestone: M1
labels: [acp, privacy, reliability]
estimate: 3
dependencies: [COCO-003]
---

# COCO-004 · Explain failures and offer a redacted connection inspector

[M1 · Live ACP & MCP Setup](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-003](COCO-003-session-readiness.md).

## Problem

Stdio keeps a bounded stderr tail and initialize can include it in a failure reason. The conversation formats a subset of login errors. There is no common inspector for failures before the first reply.

## Goal

Let a user distinguish missing tools, denied launch, login, protocol errors and dropped sessions without sharing prompt data.

## Design Notes

Use a disclosure in Providers with a compact native table. Record only approved fields at ingestion. Raw stderr and JSON payloads can contain arbitrary private content.

## Acceptance Criteria

- [ ] Show phase, instance, time, direction, method or CLI event kind, correlation ID, duration and outcome. Bound retention by bytes and age.
- [ ] Provide a filtered stderr view and JSON-RPC metadata inspector. Replace unknown text with a withheld marker. Exclude argv, headers, environment, paths, prompt bodies, image bytes and raw errors from display, history and copy.
- [ ] Provide clear, copy sanitized report, open setup and retry connection actions. Show when prompt delivery is uncertain and leave resending to the user.

## Files

- Inspect [StdioACPTransport.swift](../../CoCo/Engine/ACP/Transport/StdioACPTransport.swift), [ACPClient.swift](../../CoCo/Engine/ACP/Clients/ACPClient.swift), [ProviderError.swift](../../CoCo/Models/ACP/Provider/ProviderError.swift), [ProviderConnectionState.swift](../../CoCo/Models/ACP/Provider/ProviderConnectionState.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [ClaudeSessionClient.swift](../../CoCo/Engine/ACP/Clients/ClaudeSessionClient.swift), [CodexAppServerClient.swift](../../CoCo/Engine/ACP/Clients/CodexAppServerClient.swift).
- Proposed additions include `CoCo/Views/Settings/Providers/ProviderDiagnosticsView.swift`.

## Verification

Feed synthetic canaries split across stderr chunks, nested RPC fields and native error events. Assert absence in the UI, clipboard report and stored events. Simulate an exit storm and verify bounded memory and a single retry.
