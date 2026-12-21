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

    @discardableResult
    static func setSecret(
        _ value   : String,
        forRef ref: String
    ) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }

        let query: [CFString: Any] = [
            kSecClass      : kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: ref,
        ]
        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData] = data
        attributes[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlocked
        let status = SecItemAdd(attributes as CFDictionary, nil)
        return status == errSecSuccess
    }

    static func secret(forRef ref: String) -> String? {
        let query: [CFString: Any] = [
            kSecClass       : kSecClassGenericPassword,
            kSecAttrService : service,
            kSecAttrAccount : ref,
            kSecReturnData  : true,
            kSecMatchLimit  : kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func deleteSecret(forRef ref: String) -> Bool {
        let query: [CFString: Any] = [
            kSecClass      : kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: ref,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
#endif
