#if os(macOS)
import Foundation
import Security

/// Why the Keychain did not keep or give back a secret.
nonisolated enum KeychainSecretError: LocalizedError, Equatable {

    /// It holds no such item.
    case missing
    /// What it holds is not text.
    case unreadable
    case refused(OSStatus)

    var errorDescription: String? {
        switch self {
        case .missing:             "It is not in the macOS Keychain."
        case .unreadable:          "What the macOS Keychain holds is not text."
        case .refused(let status):
            (SecCopyErrorMessageString(status, nil) as String?) ?? "The macOS Keychain answered with error \(status)."
        }
    }
}
#endif
