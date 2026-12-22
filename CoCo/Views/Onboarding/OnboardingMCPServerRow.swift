#if os(macOS)
import SwiftUI

/// One MCP server: what it is, which agents can use it, and its switch. Where servers are managed
/// it can also be deleted, and it turns into the form's first line while it is edited.
struct OnboardingMCPServerRow: View {

    let server  : MCPServerConfig
    /// The server as it is being edited, or `nil` while the row is closed.
    var draft   : MCPServerDraft?
    let onToggle: () -> Void
    let onEdit  : () -> Void
    var onSave  : () -> Void = {}
    var onCancel: () -> Void = {}
    var onDelete: (() -> Void)?

    private var isOpen: Bool { draft != nil }

    var body: some View {
        OnboardingMCPRowHeader(
            symbol  : (draft ?? MCPServerDraft(editing: server)).symbol,
            title   : isOpen ? "Edit \(server.name)" : server.name,
            subtitle: draft?.kindText ?? summary
        ) {
            if !isOpen {
                // Out before the new name grows over them, back once the old one is gone.
                badges
                    .transition(
                        .asymmetric(
                            insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.3)),
                            removal  : .opacity.animation(.easeOut(duration: 0.08))
                        )
                    )
            }
        } controls: {
            HStack(spacing: 6) {
                // Cancel comes in ahead of the others, so no second click can land on Delete.
                if isOpen {
                    OnboardingIconButton(
                        symbol: "xmark",
                        help  : "Cancel",
                        action: onCancel
                    )
                    .transition(.opacity)
                }
                OnboardingIconButton(
                    symbol: isOpen ? "checkmark" : "pencil",
                    help  : isOpen ? "Save changes" : "Edit \(server.name)",
                    action: isOpen ? onSave : onEdit
                )
                if let onDelete {
                    OnboardingIconButton(
                        symbol: "trash",
                        help  : "Delete \(server.name)",
                        action: onDelete
                    )
                }

                Toggle(
                    "Enable \(server.name)",
                    isOn: Binding(
                        get: { server.isEnabled },
                        set: { _ in onToggle() }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .padding(.leading, 4)
            }
        }
    }

    private var badges: some View {
        HStack(spacing: 6) {
            ForEach(Self.bridges, id: \.label) { bridge in
                compatibilityBadge(bridge.label, bridge: bridge.kind)
            }

            if !server.secretRefs.isEmpty {
                Image(systemName: "key.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .help("Its secret is in the macOS Keychain")
                    .accessibilityLabel("Secret in Keychain")
            }
        }
    }

    private static let bridges: [(label: String, kind: ACPAgentProfile.BridgeKind)] = [
        ("ACP", .acp),
        ("Claude", .claudeCLI),
        ("Codex", .codexCLI),
    ]

    /// Whether an agent could use the server at all, so a switched off one keeps its badges.
    private func compatibilityBadge(
        _ label: String,
        bridge : ACPAgentProfile.BridgeKind
    ) -> some View {
        var enabled = server
        enabled.isEnabled = true
        let state = MCPServerResolver.resolve(
            global : [enabled],
            project: [],
            bridge : bridge
        )
        .first?.state ?? .disabled

        let (isSupported, help): (Bool, String) = switch state {
        case .active:                                       (true, "Works with \(label)")
        case .disabled:                                     (false, "Not available to \(label)")
        case .unsupported(let reason), .invalid(let reason): (false, reason)
        }

        return Text(label)
            .font(.caption2.weight(.medium))
            .foregroundStyle(isSupported ? Color.primary.opacity(0.75) : Color.secondary.opacity(0.6))
            .strikethrough(!isSupported)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(
                Color.primary.opacity(isSupported ? 0.08 : 0.03),
                in: Capsule()
            )
            .help(help)
            .accessibilityLabel(help)
    }

    private var summary: String {
        switch server.transport {
        case .stdio(let command, let args, _):
            "stdio · " + ([command] + args).joined(separator: " ")
        case .http(let url, _):
            "http · \(url.absoluteString)"
        case .sse(let url, _):
            "sse · \(url.absoluteString)"
        }
    }
}
#endif
