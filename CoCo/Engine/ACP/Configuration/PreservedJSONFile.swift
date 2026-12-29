import Foundation

/// A JSON file whose contents are never lost to a save: what cannot be read is first moved beside it, as
/// `<name>.corrupt-<time>.json`, and until that works nothing is written in its place. Only this account can open it.
nonisolated struct PreservedJSONFile: Sendable {

    let url: URL?

    /// Where the last `read` moved a file it could not make sense of.
    private(set) var backupURL: URL?

    /// The file could not be read, and could not be moved away either.
    private(set) var isBlocked = false

    init(url: URL?) {
        self.url = url
    }

    /// What the file holds; nil when there is none, or when it was unreadable or refused by `isKnown`.
    mutating func read<Value: Decodable>(
        _ type : Value.Type,
        isKnown: (Value) -> Bool = { _ in true }
    ) -> Value? {
        backupURL = nil
        isBlocked = false
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return nil }

        // Earlier versions left it open to the other accounts of this Mac.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        if let data = try? Data(contentsOf: url),
           let value = try? JSONDecoder().decode(type, from: data),
           isKnown(value) {
            return value
        }
        backupURL = try? Self.moveAside(url)
        isBlocked = backupURL == nil
        return nil
    }

    mutating func write(_ value: some Encodable) throws(PreservedJSONFileError) {
        guard let url else { return }

        // Whatever was in the way may be gone by now.
        if isBlocked, FileManager.default.fileExists(atPath: url.path) {
            do {
                backupURL = try Self.moveAside(url)
            } catch {
                throw .unreadable(url)
            }
        }
        isBlocked = false

        do {
            try CoCoAppSupport.ensureParentDirectory(for: url)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try CoCoAppSupport.writePrivately(encoder.encode(value), to: url)
        } catch {
            throw .failed(error)
        }
    }

    /// Whether a file that could not be read is still here, in its place or moved beside it.
    var hasUnreadableCopy: Bool {
        guard let url else { return false }

        let prefix   = Self.backupPrefix(of: url)
        let siblings = try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
        return isBlocked || siblings?.contains { $0.hasPrefix(prefix) } == true
    }

    private static func backupPrefix(of url: URL) -> String {
        "\(url.deletingPathExtension().lastPathComponent).corrupt-"
    }

    private static func moveAside(_ url: URL) throws(CocoaError) -> URL {
        let formatter        = DateFormatter()
        formatter.locale     = Locale(identifier: "en_US_POSIX")
        formatter.timeZone   = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"

        let directory = url.deletingLastPathComponent()
        let name      = backupPrefix(of: url) + formatter.string(from: Date())
        let ext       = url.pathExtension.isEmpty ? "json" : url.pathExtension
        var backup    = directory.appendingPathComponent("\(name).\(ext)")
        if FileManager.default.fileExists(atPath: backup.path) {
            backup = directory.appendingPathComponent("\(name)-\(UUID().uuidString.prefix(8)).\(ext)")
        }
        do {
            try FileManager.default.moveItem(at: url, to: backup)
        } catch {
            throw error as? CocoaError ?? CocoaError(.fileWriteUnknown)
        }
        return backup
    }
}
