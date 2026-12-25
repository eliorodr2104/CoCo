#if os(macOS)
import Foundation

/// The files earlier versions of CoCo gave a command line tool its servers and pictures in, for one turn. They can hold
/// secrets, and one that quit in the middle of a turn left them behind.
nonisolated enum CLITemporaryFile {

    private static let prefixes = ["coco-mcp-", "coco-image-"]

    /// Long enough for any turn of a CoCo that did not write its process in the name yet.
    private static let oldAge: TimeInterval = 24 * 60 * 60

    /// Removes the files whose process is gone.
    static func removeLeftovers(
        in folder: URL = FileManager.default.temporaryDirectory,
        now      : Date = .now
    ) {
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
        for file in files ?? [] {
            // One that was still being written has a dot before its name.
            let name = file.lastPathComponent.drop { $0 == "." }
            guard let prefix = prefixes.first(where: { name.hasPrefix($0) }) else { continue }

            let isLeft: Bool
            // A name with no process in it is a whole identifier, which has five parts and not six.
            let parts = name.dropFirst(prefix.count).prefix { $0 != "." }.split(separator: "-")
            if parts.count == 6, let process = pid_t(parts[0]) {
                isLeft = !isRunning(process)
            } else {
                let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                isLeft   = date.map { now.timeIntervalSince($0) > oldAge } ?? false
            }
            if isLeft { try? FileManager.default.removeItem(at: file) }
        }
    }

    private static func isRunning(_ process: pid_t) -> Bool {
        process > 0 && (kill(process, 0) == 0 || errno == EPERM)
    }
}
#endif
