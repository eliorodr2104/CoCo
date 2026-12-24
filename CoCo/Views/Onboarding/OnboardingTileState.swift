#if os(macOS)
import Foundation

/// What CoCo actually knows about a provider. `found` means an executable exists on this Mac;
/// only `verified` means the user pressed Verify and it succeeded. Providers CoCo cannot chat with yet are never
/// `found` nor `verified`.
nonisolated enum OnboardingTileState: Equatable, Sendable {

    /// Discovery has not answered yet.
    case pending
    /// Can be set up, with nothing on this Mac to discover (API keys, local server).
    case available
    case notFound
    case found
    case keySaved
    /// Its setup was checked, and nothing in CoCo can use it yet.
    case setUp
    case checking
    case verified
    case needsLogin
    case failed

    var title: String {
        switch self {
        case .pending:    "Checking this Mac"
        case .available:  "Not usable in chats yet"
        case .notFound:   "Not found"
        case .found:      "Found, not verified"
        case .keySaved:   "Key saved, not usable in chats yet"
        case .setUp:      "Set up, not usable in chats yet"
        case .checking:   "Verifying"
        case .verified:   "Verified"
        case .needsLogin: "Sign-in required"
        case .failed:     "Needs attention"
        }
    }
}
#endif
