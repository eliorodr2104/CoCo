#if os(macOS)
import Foundation

/// What the footer's one prominent button does on the screen that is showing.
nonisolated enum OnboardingFooterAction: Equatable, Sendable {

    case openWorkspace
    case openAppearance
    case start
    case provider(OnboardingPrimaryAction)
    case connectACP
    case connectingACP
    case saveServer(isNew: Bool)
    case closeServers

    var title: String {
        switch self {
        case .openWorkspace, .openAppearance: "Continue"
        case .start:                          "Start"
        case .provider(let action):           action.title
        case .connectACP:                     "Connect"
        case .connectingACP:                  "Connecting…"
        case .saveServer(let isNew):          isNew ? "Add Server" : "Save Changes"
        case .closeServers:                   "Done"
        }
    }
}
#endif
