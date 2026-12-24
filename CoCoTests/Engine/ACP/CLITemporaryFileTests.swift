#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct CLITemporaryFileTests {

    @Test("Only this account can read a file, and only those of a process that is gone are removed")
    func leftovers() throws {
        let files  = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "coco-temporary-\(UUID().uuidString)")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }

        let mine = try CLITemporaryFile.write(Data("secret".utf8), for: .mcp, extension: "json", in: folder)
        #expect(try files.attributesOfItem(atPath: mine.path)[.posixPermissions] as? Int == 0o600)
        #expect(mine.lastPathComponent.hasPrefix("coco-mcp-"))

        // No process has this number: it is over the most macOS gives.
        let gone = "9999999"
        func add(_ name: String, daysAgo: Double = 0) throws -> String {
            let file = folder.appending(path: name)
            try Data().write(to: file)
            try files.setAttributes([.modificationDate: Date.now.addingTimeInterval(-daysAgo * 86_400)], ofItemAtPath: file.path)
            return name
        }
        _ = try add("coco-mcp-\(gone)-\(UUID().uuidString).json")
        _ = try add(".coco-mcp-\(gone)-\(UUID().uuidString).json.\(UUID().uuidString)")
        _ = try add("coco-image-\(gone)-\(UUID().uuidString).png")
        // As they were named before, with no process: only an old one is surely left.
        _ = try add("coco-image-\(UUID().uuidString).png", daysAgo: 2)
        let recent = try add("coco-mcp-\(UUID().uuidString).json")
        let other  = try add("coco-notes-\(gone)-x.json", daysAgo: 9)

        CLITemporaryFile.removeLeftovers(in: folder)
        #expect(try Set(files.contentsOfDirectory(atPath: folder.path)) == [mine.lastPathComponent, recent, other])
    }
}
#endif
