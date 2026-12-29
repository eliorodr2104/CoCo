#if os(macOS)
import Foundation

/// What CoCo actually knows about a provider. `found` means an executable exists on this Mac;
/// only `verified` means it was checked and answered. Providers CoCo cannot chat with yet are never `found` nor
/// `verified`.
nonisolated enum OnboardingTileState: Equatable, Sendable {

    /// Discovery has not answered yet.
    case pending
    /// Can be set up, with nothing on this Mac to discover (API keys, local server).
    case available
    case notFound
    case found
    /// An API profile that waits for its key or its address to be saved.
    case notSetUp
    /// An API profile chats can use, whose server was not asked anything yet.
    case unverified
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
        case .notSetUp:   "Not set up yet"
        case .unverified: "Set up, not verified"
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
