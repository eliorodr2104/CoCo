---
id: COCO-001
title: "Add deterministic ACP, projection and transcript geometry tests"
status: Todo
priority: P0
milestone: M1
labels: [testing, acp, transcript]
estimate: 5
dependencies: []
---

# COCO-001 · Add deterministic ACP, projection and transcript geometry tests

[M1 · Live ACP & MCP Setup](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on no other issue.

## Problem

The project declares the application target alone. A broken final chunk or an overlap after resizing can reach users even when the app compiles.

## Goal

Give every later ticket an offline regression suite and a separate way to record signed-app evidence.

## Design Notes

Inject a scripted transport through the registry factory at the composition root. Keep the fixture store in memory. Use explicit stream events instead of timing sleeps and keep AppKit assertions on MainActor.

## Acceptance Criteria

- [ ] Add macOS unit and UI test targets to the shared test action. Launch UI fixtures without real providers, credentials, persistent defaults or sample data from the user.
- [ ] Exercise fragmented lines, malformed replies, permission cancellation, EOF and a last chunk immediately followed by completion. Assert one terminal event and exact assistant text.
- [ ] Project tied timestamps, tool updates and context events in stable order. Measure wrapped Markdown, attachments and quoted rows at two widths with a changing composer inset.
- [ ] Drive keyboard send, approval, stop and scroll restoration in a deterministic window. Assert no overlapping frames and retain the visible anchor.

## Files

- Inspect [project.xcproj](../../CoCo.xcodeproj/project.xcproj), [ACPTransport.swift](../../CoCo/Core/ACP/ACPTransport.swift), [ProviderRegistry.swift](../../CoCo/Engine/ACP/Registry/ProviderRegistry.swift), [ConversationProjection.swift](../../CoCo/Views/Conversation/Transcript/Source/ConversationProjection.swift), [RowGeometry.swift](../../CoCo/Views/Conversation/Transcript/Rows/Preparation/RowGeometry.swift), [TranscriptLayout.swift](../../CoCo/Views/Conversation/Transcript/Layout/TranscriptLayout.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift).
- Proposed additions include `CoCoTests/Engine/ACP/Clients/ACPClientTests.swift`, `CoCoUITests/Views/Shell/ShellViewTests.swift`.

## Verification

Run `xcodebuild test -project CoCo.xcodeproj -scheme CoCo -destination "platform=macOS"` twice from clean fixture state. Record target counts, failures and warnings. Verify teardown removes isolated suites and files.
