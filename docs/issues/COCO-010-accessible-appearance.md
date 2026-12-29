---
id: COCO-010
title: "Qualify Light Mode and accessible interaction states"
status: Backlog
priority: P1
milestone: M2
labels: [accessibility, design, transcript]
estimate: 3
dependencies: [COCO-001]
---

# COCO-010 · Qualify Light Mode and accessible interaction states

[M2 · Onboarding & Settings](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-001](COCO-001-test-targets.md).

## Problem

The conversation forces dark appearance. Some animations and material paths already check system preferences. Those checks do not establish readable Light Mode, usable keyboard focus or VoiceOver coverage.

## Goal

Keep the same hierarchy and actions with either appearance and with motion or transparency reduced.

## Design Notes

Use semantic colors on the reading surface. Reserve glass for controls. Give static status text the same meaning as shimmer and morph. Preserve prepared text metrics and file icon alignment.

## Acceptance Criteria

- [ ] Follow the system appearance. Inspect empty, streaming, failure, code, selected text, permission, droplet and attachment states in light and dark. Document contrast checks and fixes.
- [ ] Toggle Reduce Motion and Reduce Transparency independently and together while open. Suppress decorative motion, use opaque fallbacks and retain focus and hit targets.
- [ ] Verify VoiceOver order and names for links, tool disclosure, queue, approval choices and popup dismissal. Avoid announcing every streamed token. Ensure keyboard-only recovery from an error.

## Files

- Inspect [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift), [MotionPreferences.swift](../../CoCo/Core/Motion/MotionPreferences.swift), [LiquidGlassSurface.swift](../../CoCo/Components/Effects/LiquidGlassSurface.swift), [ComposerDroplet.swift](../../CoCo/Views/Conversation/Composer/Popups/ComposerDroplet.swift), [ShimmerTextView.swift](../../CoCo/Components/Effects/ShimmerTextView.swift), [MetalBlurMorphView.swift](../../CoCo/Components/Metal/MetalBlurMorphView.swift), [TranscriptColors.swift](../../CoCo/Views/Conversation/Transcript/Style/TranscriptColors.swift), [TranscriptRowView+Accessibility.swift](../../CoCo/Views/Conversation/Transcript/Rows/RowView/TranscriptRowView+Accessibility.swift), [AgentInteractionBubbleView.swift](../../CoCo/Views/Conversation/Transcript/Rows/Interaction/AgentInteractionBubbleView.swift).

## Verification

Run the UI suite at narrow and wide sizes. Record the appearance and accessibility matrix, including live preference changes. Manually check VoiceOver, focus restoration and increased contrast. Mark any uninspected combinations explicitly.
