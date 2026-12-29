#if os(macOS)
import Foundation

extension OnboardingViewModel {

    var footerAction: OnboardingFooterAction {
        switch phase {
        case .switcher:
            .openWorkspace
        case .detail(let provider):
            if acpSetup(of: provider).isInstalling {
                .connectingACP
            } else if isACPNextStep(for: provider) {
                .connectACP
            } else {
                .provider(primaryAction(for: provider))
            }
        case .workspace:
            .openAppearance
        case .mcp:
            isMCPEditorOpen && !mcpDraft.isEmpty
                ? .saveServer(isNew: !mcpDraft.isEditing)
                : .closeServers
        case .theme:
            .start
        }
    }

    var isFooterActionEnabled: Bool {
        switch (footerAction, phase) {
        case (.connectingACP, _):                    false
        case (.provider, .detail(let provider)): isPrimaryActionEnabled(for: provider)
        default:                                     true
        }
    }

    /// Whether the footer offers a way out next to its action: while a check runs, and while a server
    /// is being written.
    var canCancelFooterAction: Bool {
        switch footerAction {
        case .provider(.verifying), .saveServer: true
        default:                                 false
        }
    }

    func cancelFooterAction() {
        switch footerAction {
        case .provider(.verifying): cancelRunningVerification()
        case .saveServer:           closeMCPEditor()
        default:                    break
        }
    }
}
#endif
