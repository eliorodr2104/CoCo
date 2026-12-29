#if os(macOS)
import Foundation
import Security
import Testing
@testable import CoCo

/// Only with answers made up here: the Mac's own Keychain is never asked.
struct KeychainSecretStoreTests {

    @Test("A secret is updated in place, and added only when there is none")
    func updatesFirst() throws {
        var added = 0
        try KeychainSecretStore.setSecret("new", forRef: "r", update: { query, change in
            let query = query as NSDictionary
            #expect(query[kSecAttrAccount] as? String == "r" && query[kSecAttrService] as? String == KeychainSecretStore.service)
            #expect((change as NSDictionary)[kSecValueData] as? Data == Data("new".utf8))
            return errSecSuccess
        }, add: { _ in
            added += 1
            return errSecSuccess
        })
        #expect(added == 0)

        try KeychainSecretStore.setSecret("new", forRef: "r", update: { _, _ in errSecItemNotFound }, add: { item in
            #expect((item as NSDictionary)[kSecValueData] as? Data == Data("new".utf8))
            added += 1
            return errSecSuccess
        })
        #expect(added == 1)
    }

    @Test("What the Keychain refuses is told, and nothing else is tried")
    func refuses() {
        #expect(throws: KeychainSecretError.refused(errSecInteractionNotAllowed)) {
            try KeychainSecretStore.setSecret("new", forRef: "r", update: { _, _ in errSecInteractionNotAllowed }, add: { _ in
                Issue.record("Added over an item that is there")
                return errSecSuccess
            })
        }
        #expect(throws: KeychainSecretError.refused(errSecAuthFailed)) {
            try KeychainSecretStore.setSecret("new", forRef: "r", update: { _, _ in errSecItemNotFound }, add: { _ in errSecAuthFailed })
        }
        #expect(KeychainSecretError.refused(errSecAuthFailed).localizedDescription.isEmpty == false)
    }
}
#endif
