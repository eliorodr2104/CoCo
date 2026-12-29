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

    /// Puts `data` in the place of `url` in one step, in a file only this account can open from its first byte.
    static func writePrivately(_ data: Data, to url: URL) throws {
        let target = url.resolvingSymlinksInPath()
        let draft  = target.deletingLastPathComponent()
            .appendingPathComponent(".\(target.lastPathComponent).\(UUID().uuidString)")
        let descriptor = open(draft.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }

        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try file.write(contentsOf: data)
            try file.synchronize()
            try file.close()
            guard rename(draft.path, target.path) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        } catch {
            try? FileManager.default.removeItem(at: draft)
            throw error
        }
    }
}
