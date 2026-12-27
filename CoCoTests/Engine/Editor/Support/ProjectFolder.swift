import Foundation
import Testing
@testable import CoCo

/// A project on disk for one test, beside a folder that is not part of it. Both go with it.
nonisolated final class ProjectFolder: Sendable {

    let base   : URL
    let root   : URL
    let outside: URL

    init(_ files: [String: String] = [:]) throws {
        base    = FileManager.default.temporaryDirectory.appending(path: "coco-editor-\(UUID().uuidString)")
        root    = base.appending(path: "Project", directoryHint: .isDirectory)
        outside = base.appending(path: "Outside", directoryHint: .isDirectory)
        for folder in [root, outside] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for (path, text) in files { try write(text, to: path) }
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    func url(_ path: String) -> URL { root.appending(path: path) }

    /// In one step, as most editors and agents write.
    func write(_ text: String, to path: String) throws {
        try write(Data(text.utf8), to: path)
    }

    func write(_ data: Data, to path: String) throws {
        let url = url(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    func text(_ path: String) -> String? {
        (try? Data(contentsOf: url(path))).map { String(decoding: $0, as: UTF8.self) }
    }

    /// When the file was last written, moved, or put aside for another even for a moment.
    func changeDate(of path: String) -> Date? {
        try? url(path).resourceValues(forKeys: [.attributeModificationDateKey]).attributeModificationDate
    }

    func remove(_ path: String) throws {
        try FileManager.default.removeItem(at: url(path))
    }

    func link(_ path: String, to destination: URL) throws {
        try FileManager.default.createSymbolicLink(at: url(path), withDestinationURL: destination)
    }

    func permissions(_ path: String) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url(path).path(percentEncoded: false))
        return try #require(attributes[.posixPermissions] as? Int)
    }

    func setPermissions(_ permissions: Int, of path: String) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url(path).path(percentEncoded: false))
    }
}
