import Foundation

/// What the bundle says of updates, when it says enough to trust one.
nonisolated struct UpdateConfiguration: Equatable, Sendable {

    static let releases = URL(string: "https://github.com/eliorodr2104/CoCo/releases/latest")

    /// An EdDSA (ed25519) public key is this many bytes.
    private static let keyLength = 32

    let publicKey: String
    let feed     : URL

    /// Nil without a feed, and with a key that is missing, was never filled in or is not a key.
    init?(info: [String: Any]) {
        guard let key = (info["SUPublicEDKey"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              Data(base64Encoded: key)?.count == Self.keyLength,
              let address = info["SUFeedURL"] as? String, let feed = URL(string: address), feed.scheme != nil
        else { return nil }

        self.publicKey = key
        self.feed      = feed
    }
}
