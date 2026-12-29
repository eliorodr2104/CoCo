#if os(macOS)
import Foundation

/// The key of an API profile in the Keychain. The server it was given for is part of the item's name, so a key cannot
/// be found, and so cannot be sent, for any other. macOS may stop to ask the person: never on the main actor.
nonisolated struct CLIProxyKeychain: Sendable {

    /// `APIProfileKind.keychainScope`: whose keys these are.
    var scope = APIProfileKind.cliProxy.keychainScope

    var read  : @Sendable (_ ref: String) throws(KeychainSecretError) -> String = { ref throws(KeychainSecretError) in
        try KeychainSecretStore.secret(forRef: ref)
    }
    var write : @Sendable (_ key: String, _ ref: String) throws(KeychainSecretError) -> Void = { key, ref throws(KeychainSecretError) in
        try KeychainSecretStore.setSecret(key, forRef: ref)
    }
    var delete: @Sendable (_ ref: String) -> Bool = { KeychainSecretStore.deleteSecret(forRef: $0) }

    static func ref(
        for origin: String,
        scope     : String = APIProfileKind.cliProxy.keychainScope
    ) -> String {
        "\(KeychainSecretStore.refPrefix)\(scope):\(origin)"
    }

    @concurrent
    func key(for origin: String) async throws(KeychainSecretError) -> String {
        try read(Self.ref(for: origin, scope: scope))
    }

    @concurrent
    func save(_ key: String, for origin: String) async throws(KeychainSecretError) {
        try write(key, Self.ref(for: origin, scope: scope))
    }

    @concurrent
    func removeKey(for origin: String) async -> Bool {
        delete(Self.ref(for: origin, scope: scope))
    }
}
#endif
