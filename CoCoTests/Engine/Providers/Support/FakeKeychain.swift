#if os(macOS)
import Foundation
import Security
import Synchronization
@testable import CoCo

/// Stands in for the Keychain: the Mac's own is never asked.
nonisolated final class FakeKeychain: Sendable {

    private let items      = Mutex<[String: String]>([:])
    private let allowsSaves: Bool

    init(allowsSaves: Bool = true) {
        self.allowsSaves = allowsSaves
    }

    var contents: [String: String] { items.withLock { $0 } }

    func forgetAll() {
        items.withLock { $0 = [:] }
    }

    var keychain: CLIProxyKeychain {
        CLIProxyKeychain(
            read: { ref throws(KeychainSecretError) in
                guard let key = self.contents[ref] else { throw .missing }
                return key
            },
            write: { key, ref throws(KeychainSecretError) in
                guard self.allowsSaves else { throw .refused(errSecAuthFailed) }
                self.items.withLock { $0[ref] = key }
            },
            delete: { ref in
                self.items.withLock { $0[ref] = nil }
                return true
            }
        )
    }
}
#endif
