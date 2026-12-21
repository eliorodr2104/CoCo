import Foundation

/// Resolves CoCo's Application Support directory for local JSON configuration stores.
nonisolated enum CoCoAppSupport {

    static func fileURL(named fileName: String) -> URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("CoCo", isDirectory: true)
        return directory.appendingPathComponent(fileName, isDirectory: false)
    }

    static func ensureParentDirectory(for fileURL: URL) throws {
        let folder = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at                         : folder,
            withIntermediateDirectories: true
        )
    }
}
