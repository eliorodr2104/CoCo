#if os(macOS)
import Foundation

/// The files a command line tool reads its servers and pictures from during one turn. They can hold secrets: only
/// this account opens them, and what a CoCo that quit in the middle of a turn left behind goes at the next launch.
nonisolated enum CLITemporaryFile {

    enum Purpose: String, CaseIterable {
        case mcp
        case image

        var prefix: String { "coco-\(rawValue)-" }
    }

    /// Long enough for any turn of a CoCo that did not write its process in the name yet.
    private static let oldAge: TimeInterval = 24 * 60 * 60

    /// Writes `data` to a new file named after this process, so that another CoCo leaves it alone.
    static func write(
        _ data       : Data,
        for purpose  : Purpose,
        extension ext: String,
        in folder    : URL = FileManager.default.temporaryDirectory
    ) throws -> URL {
        let name = "\(purpose.prefix)\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString).\(ext)"
        let url  = folder.appending(path: name)
        try CoCoAppSupport.writePrivately(data, to: url)
        return url
    }

    /// Removes the files whose process is gone.
    static func removeLeftovers(
        in folder: URL = FileManager.default.temporaryDirectory,
        now      : Date = .now
    ) {
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
        for file in files ?? [] {
            // One that was still being written has a dot before its name.
            let name = file.lastPathComponent.drop { $0 == "." }
            guard let purpose = Purpose.allCases.first(where: { name.hasPrefix($0.prefix) }) else { continue }

            let isLeft: Bool
            // A name with no process in it is a whole identifier, which has five parts and not six.
            let parts = name.dropFirst(purpose.prefix.count).prefix { $0 != "." }.split(separator: "-")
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
