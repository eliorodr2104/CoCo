---
id: COCO-003
title: "Verify session readiness and rebuild closed transports"
status: Backlog
priority: P0
milestone: M1
labels: [acp, providers, reliability]
estimate: 5
dependencies: [COCO-001]
---

# COCO-003 · Verify session readiness and rebuild closed transports

[M1 · Live ACP & MCP Setup](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-001](COCO-001-test-targets.md).

## Problem

ACP initialize advertises file reads, writes and terminals while the request dispatcher handles permissions only. Native connect resolves a path. EOF finishes streams while the registry can retain the client. A successful lookup cannot qualify a session.

## Goal

Make the first prompt and the next connection after failure predictable on a signed, sandboxed Mac.

## Design Notes

Keep the registry as the single reconnect owner. Distinguish discovery, process start, protocol readiness, authentication evidence and session success. Use a user-selected project for any session probe. Preserve sandbox settings during qualification.

## Acceptance Criteria

- [ ] Advertise only implemented methods. Validate the returned ACP version, parse capabilities and reject unsupported versions before session/new. Never silently substitute the home folder for a missing project.
- [ ] Bound startup and session creation with cancellation. On close or timeout, settle waiters once, retire the transport and listener, then create fresh streams on explicit retry. Ignore events from old generations.
- [ ] Use a documented, non-mutating native status check where available. Otherwise report authentication unknown. Require consent before any real prompt and never automatically replay an ambiguous send.
- [ ] Run a signed-app smoke check per offered bridge with a disposable project. Record launch, folder access, auth, first reply, cancellation and reconnection separately. Disable unqualified routes with an actionable explanation.

## Files

- Inspect [ACPClient.swift](../../CoCo/Engine/ACP/Clients/ACPClient.swift), [ProviderClientProtocol.swift](../../CoCo/Core/ACP/ProviderClientProtocol.swift), [ACPProtocolVersion.swift](../../CoCo/Models/ACP/Protocol/ACPProtocolVersion.swift), [ProviderCapabilities.swift](../../CoCo/Models/ACP/Provider/ProviderCapabilities.swift), [StdioACPTransport.swift](../../CoCo/Engine/ACP/Transport/StdioACPTransport.swift), [ProviderRegistry.swift](../../CoCo/Engine/ACP/Registry/ProviderRegistry.swift), [ClaudeSessionClient.swift](../../CoCo/Engine/ACP/Clients/ClaudeSessionClient.swift), [CodexAppServerClient.swift](../../CoCo/Engine/ACP/Clients/CodexAppServerClient.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift), [project.xcproj](../../CoCo.xcodeproj/project.xcproj).

## Verification

Replay mismatched versions, missing handlers, hangs, concurrent connect, EOF during initialize and EOF mid-reply. Retry with a second transport and verify exactly one delivery. Record signed build results independently of fixtures.
