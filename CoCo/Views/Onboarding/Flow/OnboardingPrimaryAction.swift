#if os(macOS)
import Foundation

/// The one prominent button of a provider's setup screen, derived from its step progress.
nonisolated enum OnboardingPrimaryAction: Equatable, Sendable {

    case checkAgain
    case saveKey
    case verify
    case verifying
    case done

    var title: String {
        switch self {
        case .checkAgain: "Check Again"
        case .saveKey:    "Save Key"
        case .verify:     "Verify Connection"
        case .verifying:  "Verifying…"
        case .done:       "Done"
        }
    }
}
#endif
