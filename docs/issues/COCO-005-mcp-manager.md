---
id: COCO-005
title: "Manage effective MCP servers by project and bridge"
status: Backlog
priority: P1
milestone: M1
labels: [mcp, settings, privacy]
estimate: 5
dependencies: [COCO-002, COCO-003]
---

# COCO-005 · Manage effective MCP servers by project and bridge

[M1 · Live ACP & MCP Setup](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-002](COCO-002-provider-discovery.md), [COCO-003](COCO-003-session-readiness.md).

## Problem

The registry exposes one array. ACP filters enabled entries, Claude builds temporary JSON and Codex ignores the input. A global enabled indicator could promise unavailable tools or disclose a server to the wrong workspace.

## Goal

Show exactly which tools a new session will receive and why.

## Design Notes

Use a Tools list and detail form. Resolve a project override by stable server ID over global defaults. Keep the project choice local to CoCo and key it to the approved folder identity until durable projects land.

## Acceptance Criteria

- [ ] Support create, edit, disable, delete and revert to inherited for stdio, HTTP and SSE. Validate duplicate names, literal arguments, endpoints and header fields. Require explicit trust before launching a command.
- [ ] Show source and effective state per profile. Gate remote transports on capabilities. Verify Claude transport serialization separately for HTTP and SSE. Label Codex injection unsupported until proven.
- [ ] Keep secrets in Keychain through references. Never write them to ordinary preferences or logs. Withhold secret-bearing configurations from bridges lacking a protected handoff. Limit temporary file access and clean up on failure and cancellation.
- [ ] Preview additions and omissions before a session starts. Mark active sessions pending restart and apply only on consent or next session. Never rewrite a provider’s own configuration.

## Files

- Inspect [MCPServerConfig.swift](../../CoCo/Models/ACP/Protocol/MCPServerConfig.swift), [ProviderRegistry.swift](../../CoCo/Engine/ACP/Registry/ProviderRegistry.swift), [ACPClient.swift](../../CoCo/Engine/ACP/Clients/ACPClient.swift), [ProviderCapabilities.swift](../../CoCo/Models/ACP/Provider/ProviderCapabilities.swift), [ClaudeSessionClient.swift](../../CoCo/Engine/ACP/Clients/ClaudeSessionClient.swift), [CodexAppServerClient.swift](../../CoCo/Engine/ACP/Clients/CodexAppServerClient.swift), [ConversationViewModel.swift](../../CoCo/Views/Conversation/ConversationViewModel.swift).
- Proposed additions include `CoCo/Views/Settings/Tools/MCPServersView.swift`, `CoCo/Engine/ACP/Configuration/MCPServerResolver.swift`.

## Verification

Compare synthetic payloads for two projects sharing one global server, a disabled override, missing reference, duplicate name and unsupported URL transport. Inspect temporary file permissions and cleanup with dummy values. Verify a fresh session sees only the intended entries.
