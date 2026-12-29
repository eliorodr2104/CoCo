#if os(macOS)
import Foundation
import Security

/// Stores and retrieves secret MCP header or environment values in the macOS Keychain so
/// plaintext secrets never enter JSON preferences or diagnostic reports (`COCO-005`).
nonisolated enum KeychainSecretStore {

    static let service   = "dev.coco.mcp"
    static let refPrefix = "coco-keychain:"

    static func referenceKey(for serverID: UUID, field: String) -> String {
        "\(refPrefix)\(serverID.uuidString):\(field)"
    }

    static func isReference(_ value: String) -> Bool {
        value.hasPrefix(refPrefix)
    }

    /// Puts `value` in the place of what `ref` holds, or adds it when there is nothing yet. The earlier value is
    /// never deleted first: when this throws it is still there.
    static func setSecret(
        _ value   : String,
        forRef ref: String,
        update    : (CFDictionary, CFDictionary) -> OSStatus = SecItemUpdate,
        add       : (CFDictionary) -> OSStatus = { SecItemAdd($0, nil) }
    ) throws(KeychainSecretError) {
        let data   = Data(value.utf8)
        let query  = item(ref)
        var status = update(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            let new: [CFString: Any] = [
                kSecValueData     : data,
                kSecAttrAccessible: kSecAttrAccessibleWhenUnlocked,
            ]
            status = add(query.merging(new) { _, new in new } as CFDictionary)
        }
        guard status == errSecSuccess else { throw .refused(status) }
    }

    static func secret(forRef ref: String) throws(KeychainSecretError) -> String {
        var query = item(ref)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status != errSecItemNotFound else { throw .missing }
        guard status == errSecSuccess else { throw .refused(status) }
        guard let data = result as? Data, let text = String(data: data, encoding: .utf8) else { throw .unreadable }

        return text
    }

    /// Whether there is an item for `ref`, without opening it: macOS has nothing to ask the person.
    static func hasSecret(forRef ref: String) -> Bool {
        SecItemCopyMatching(item(ref) as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    static func deleteSecret(forRef ref: String) -> Bool {
        let status = SecItemDelete(item(ref) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private static func item(_ ref: String) -> [CFString: Any] {
        [
            kSecClass      : kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: ref,
        ]
    }
}
#endif
